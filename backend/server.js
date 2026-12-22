import express from "express";
import multer from "multer";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import sharp from "sharp";
import { createRemoteJWKSet, jwtVerify } from "jose";

const app = express();
app.disable("x-powered-by");
app.use(helmet());

function readPositiveInteger(name, fallback, maximum) {
  const raw = process.env[name];
  if (raw === undefined || raw === "") return fallback;
  const value = Number(raw);
  if (!Number.isInteger(value) || value < 1 || value > maximum) {
    throw new Error(name + " must be an integer between 1 and " + maximum);
  }
  return value;
}

const trustProxyHops = process.env.TRUST_PROXY_HOPS === undefined
  ? (process.env.RENDER === "true" ? 1 : 0)
  : Number(process.env.TRUST_PROXY_HOPS);
if (!Number.isInteger(trustProxyHops) || trustProxyHops < 0 || trustProxyHops > 5) {
  throw new Error("TRUST_PROXY_HOPS must be an integer between 0 and 5");
}
if (trustProxyHops > 0) app.set("trust proxy", trustProxyHops);

const authIssuer = process.env.AUTH_ISSUER || "";
const authAudience = process.env.AUTH_AUDIENCE || "";
const jwksUrl = process.env.AUTH_JWKS_URL || "";
let remoteJwks = null;
let authConfigurationError = "";

if (authIssuer && authAudience && jwksUrl) {
  try {
    const parsedJwksUrl = new URL(jwksUrl);
    if (parsedJwksUrl.protocol !== "https:" &&
        !(process.env.NODE_ENV !== "production" && parsedJwksUrl.hostname === "localhost")) {
      throw new Error("AUTH_JWKS_URL must use HTTPS");
    }
    remoteJwks = createRemoteJWKSet(parsedJwksUrl);
  } catch (error) {
    authConfigurationError = error instanceof Error ? error.message : "Invalid authentication configuration";
  }
}

const aiAuthReady = Boolean(remoteJwks && authIssuer && authAudience) && !authConfigurationError;
const cloudflareAccountId = process.env.CLOUDFLARE_ACCOUNT_ID || "";
const cloudflareApiToken = process.env.CLOUDFLARE_API_TOKEN || "";
const cloudflareImageModel = process.env.CLOUDFLARE_IMAGE_MODEL ||
  "@cf/black-forest-labs/flux-2-klein-4b";
const supportedImageModels = new Set(["@cf/black-forest-labs/flux-2-klein-4b"]);
const aiProviderReady = Boolean(cloudflareAccountId && cloudflareApiToken &&
  supportedImageModels.has(cloudflareImageModel));

if (authConfigurationError) {
  console.error("AI authentication configuration is invalid:", authConfigurationError);
}

function requireHttps(req, res, next) {
  if (process.env.NODE_ENV === "production" && !req.secure) {
    return res.status(400).json({ error: "HTTPS is required." });
  }
  return next();
}

async function requireUserToken(req, res, next) {
  if (!aiAuthReady) {
    return res.status(503).json({
      error: "AI editing is disabled until OIDC authentication is configured."
    });
  }
  const authorization = req.get("authorization") || "";
  const match = authorization.match(/^Bearer ([A-Za-z0-9._~-]+)$/);
  if (!match) {
    return res.status(401).json({ error: "A valid sign-in token is required." });
  }
  try {
    const verified = await jwtVerify(match[1], remoteJwks, {
      issuer: authIssuer,
      audience: authAudience,
      algorithms: ["RS256", "ES256"]
    });
    if (!verified.payload.sub) {
      return res.status(401).json({ error: "The sign-in token is invalid." });
    }
    req.authenticatedUserId = verified.payload.sub;
    return next();
  } catch {
    return res.status(401).json({ error: "The sign-in token is invalid or expired." });
  }
}

function hasValidImageSignature(buffer, mimeType) {
  if (!Buffer.isBuffer(buffer)) return false;
  if (mimeType === "image/png") {
    return buffer.length >= 8 && buffer.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
  }
  if (mimeType === "image/jpeg") {
    return buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff;
  }
  if (mimeType === "image/webp") {
    return buffer.length >= 12 && buffer.toString("ascii", 0, 4) === "RIFF" && buffer.toString("ascii", 8, 12) === "WEBP";
  }
  return false;
}

function hasPngSignature(buffer) {
  return Buffer.isBuffer(buffer) && buffer.length >= 8 &&
    buffer.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
}

function modelDimension(value) {
  return Math.min(1920, Math.max(256, Math.round(value / 64) * 64));
}

const rateWindowMs = readPositiveInteger("AI_RATE_WINDOW_MS", 15 * 60 * 1000, 24 * 60 * 60 * 1000);
const rateLimitCount = readPositiveInteger("AI_RATE_LIMIT", 5, 100);
const imageEditLimiter = rateLimit({
  windowMs: rateWindowMs,
  limit: rateLimitCount,
  standardHeaders: "draft-8",
  legacyHeaders: false,
  message: { error: "Too many image-edit requests. Try again later." }
});

const upload = multer({
  storage: multer.memoryStorage(),
  limits: {
    fileSize: 50 * 1024 * 1024,
    files: 2,
    fields: 1,
    fieldSize: 4 * 1024,
    parts: 3
  },
  fileFilter: (_req, file, callback) => {
    const allowed = ["image/jpeg", "image/png", "image/webp"];
    callback(allowed.includes(file.mimetype) ? null : new Error("Unsupported image type"), allowed.includes(file.mimetype));
  }
});

app.get("/health", (_req, res) => res.json({
  status: "ok",
  ai_enabled: aiAuthReady && aiProviderReady,
  provider: "cloudflare-workers-ai"
}));

app.post(
  "/image-edit",
  requireHttps,
  imageEditLimiter,
  requireUserToken,
  upload.fields([{ name: "image", maxCount: 1 }, { name: "mask", maxCount: 1 }]),
  async (req, res) => {
    try {
      if (!aiProviderReady) {
        return res.status(503).json({ error: "Cloudflare Workers AI is not configured." });
      }

      const prompt = String(req.body.prompt || "").trim();
      if (!prompt || prompt.length > 2000) {
        return res.status(400).json({ error: "Prompt is required and must be at most 2000 characters." });
      }

      const sourceFile = req.files?.image?.[0];
      const maskFile = req.files?.mask?.[0];
      if (!sourceFile || !maskFile) {
        return res.status(400).json({ error: "Both an image and a selection mask are required." });
      }
      if (sourceFile.mimetype !== "image/png" ||
          !hasValidImageSignature(sourceFile.buffer, sourceFile.mimetype)) {
        return res.status(415).json({ error: "The source image must be a valid PNG." });
      }
      if (maskFile.mimetype !== "image/png" ||
          !hasValidImageSignature(maskFile.buffer, "image/png") ||
          maskFile.buffer.length >= 4 * 1024 * 1024) {
        return res.status(415).json({ error: "The selection mask must be a PNG smaller than 4 MB." });
      }

      const [sourceMetadata, maskMetadata] = await Promise.all([
        sharp(sourceFile.buffer, { limitInputPixels: 16777216 }).metadata(),
        sharp(maskFile.buffer, { limitInputPixels: 16777216 }).metadata()
      ]);
      const width = sourceMetadata.width;
      const height = sourceMetadata.height;
      if (!width || !height || !maskMetadata.width || !maskMetadata.height ||
          width !== maskMetadata.width || height !== maskMetadata.height ||
          width * height > 16777216 || !maskMetadata.hasAlpha) {
        return res.status(400).json({
          error: "The selection mask must have an alpha channel and exactly match the source image dimensions."
        });
      }

      // FLUX.2 klein accepts reference images smaller than 512x512. Keep the
      // original aspect ratio and composite the generated result through the
      // transparent selection area locally, because the model has no mask input.
      const modelInput = await sharp(sourceFile.buffer, { limitInputPixels: 16777216 })
        .resize({ width: 511, height: 511, fit: "inside", withoutEnlargement: true })
        .png()
        .toBuffer();
      const modelInputMetadata = await sharp(modelInput).metadata();
      const outputWidth = modelDimension(modelInputMetadata.width || 511);
      const outputHeight = modelDimension(modelInputMetadata.height || 511);

      const editingInstructions = [
        "Edit the supplied reference image according to the user's request.",
        "Understand Arabic, Egyptian colloquial Arabic, Modern Standard Arabic, and English.",
        "Interpret short style requests naturally when the intent is clear.",
        "Preserve the original subject, recognizable identity, composition, pose, and important details unless the user explicitly requests a change.",
        "Create a coherent, polished, photorealistic result with natural lighting, textures, perspective, and edges.",
        "Do not add unrelated objects or change parts of the scene without a reason in the user's request.",
        "The server will apply the result only inside the user's selected transparent mask area."
      ].join(" ");
      const form = new FormData();
      form.append("prompt", editingInstructions + " User request: " + prompt);
      form.append("input_image_0", new Blob([modelInput], { type: "image/png" }), "reference.png");
      form.append("width", String(outputWidth));
      form.append("height", String(outputHeight));

      const endpoint = "https://api.cloudflare.com/client/v4/accounts/" +
        encodeURIComponent(cloudflareAccountId) + "/ai/run/" + encodeURIComponent(cloudflareImageModel);
      const upstream = await fetch(endpoint, {
        method: "POST",
        headers: { Authorization: "Bearer " + cloudflareApiToken },
        body: form,
        signal: AbortSignal.timeout(110000)
      });

      if (!upstream.ok) {
        // Do not forward provider bodies or account details to the mobile client.
        if (upstream.status === 429) {
          return res.status(429).json({
            error: "Cloudflare AI is temporarily unavailable or the free daily allowance has been used."
          });
        }
        return res.status(502).json({ error: "The image provider could not complete this request." });
      }

      const payload = await upstream.json().catch(() => ({}));
      const encoded = payload?.result?.image;
      if (typeof encoded !== "string" || encoded.length === 0 || encoded.length > 32 * 1024 * 1024) {
        return res.status(502).json({ error: "Cloudflare returned an invalid image." });
      }

      const generatedImage = Buffer.from(encoded, "base64");
      if (generatedImage.length === 0 || generatedImage.length > 24 * 1024 * 1024) {
        return res.status(502).json({ error: "Cloudflare returned an invalid image." });
      }

      const generatedAtSourceSize = await sharp(generatedImage, { limitInputPixels: 16777216 })
        .resize(width, height, { fit: "fill" })
        .png()
        .toBuffer();

      // In the app's mask format, transparent pixels are editable. Invert the
      // alpha channel to create a compositing alpha: selected=opaque, protected=transparent.
      const editableAlpha = await sharp(maskFile.buffer)
        .extractChannel(3)
        .negate()
        .raw()
        .toBuffer();
      const whiteRgb = await sharp({
        create: { width, height, channels: 3, background: { r: 255, g: 255, b: 255 } }
      }).png().toBuffer();
      const editableMaskRgba = await sharp(whiteRgb)
        .joinChannel({ input: editableAlpha, raw: { width, height, channels: 1 } })
        .png()
        .toBuffer();

      const generatedSelection = await sharp(generatedAtSourceSize)
        .composite([{ input: editableMaskRgba, blend: "dest-in" }])
        .png()
        .toBuffer();
      const finalImage = await sharp(sourceFile.buffer, { limitInputPixels: 16777216 })
        .composite([{ input: generatedSelection, left: 0, top: 0, blend: "over" }])
        .png()
        .toBuffer();

      res.set("Content-Type", "image/png");
      res.set("Cache-Control", "no-store");
      res.set("X-Content-Type-Options", "nosniff");
      return res.status(200).send(finalImage);
    } catch (error) {
      if (error?.name === "TimeoutError" || error?.name === "AbortError") {
        return res.status(504).json({ error: "Image provider timed out. Please try again." });
      }
      console.error("Image edit request failed:", error instanceof Error ? error.name : "UnknownError");
      return res.status(500).json({ error: "Image editing failed. Please try again later." });
    }
  }
);

app.use((error, _req, res, _next) => {
  const status = error instanceof multer.MulterError
    ? 413
    : error?.message === "Unsupported image type" ? 415 : 400;
  res.status(status).json({
    error: status === 413
      ? "The uploaded image or request is too large."
      : status === 415 ? "Only JPEG, PNG, and WebP images are supported."
      : "Invalid image-edit request."
  });
});

const port = Number(process.env.PORT || 8080);
app.listen(port, "0.0.0.0", () => {
  console.log("AI Studio image backend listening on " + port);
  if (!aiAuthReady) {
    console.warn("AI editing is disabled: configure AUTH_JWKS_URL, AUTH_ISSUER, and AUTH_AUDIENCE.");
  }
  if (!aiProviderReady) {
    console.warn("AI editing is disabled: configure CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN.");
  }
});
