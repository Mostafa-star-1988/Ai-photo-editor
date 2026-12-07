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
  ai_enabled: aiAuthReady && Boolean(process.env.OPENAI_API_KEY)
}));

app.post(
  "/image-edit",
  requireHttps,
  imageEditLimiter,
  requireUserToken,
  upload.fields([{ name: "image", maxCount: 1 }, { name: "mask", maxCount: 1 }]),
  async (req, res) => {
    try {
      if (!process.env.OPENAI_API_KEY) {
        return res.status(503).json({ error: "Image editing provider is not configured." });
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
        return res.status(415).json({ error: "The source image must be a valid PNG when using a transparent PNG selection mask." });
      }
      if (!hasValidImageSignature(maskFile.buffer, "image/png") ||
          maskFile.buffer.length >= 4 * 1024 * 1024) {
        return res.status(415).json({ error: "The selection mask must be a PNG smaller than 4 MB." });
      }

      const [sourceMetadata, maskMetadata] = await Promise.all([
        sharp(sourceFile.buffer, { limitInputPixels: 16777216 }).metadata(),
        sharp(maskFile.buffer, { limitInputPixels: 16777216 }).metadata()
      ]);
      if (!sourceMetadata.width || !sourceMetadata.height ||
          !maskMetadata.width || !maskMetadata.height ||
          sourceMetadata.width !== maskMetadata.width ||
          sourceMetadata.height !== maskMetadata.height ||
          sourceMetadata.width * sourceMetadata.height > 16777216 ||
          !maskMetadata.hasAlpha) {
        return res.status(400).json({
          error: "The selection mask must have an alpha channel and exactly match the source image dimensions."
        });
      }

      const form = new FormData();
      const imageQuality = process.env.OPENAI_IMAGE_QUALITY || "high";
      if (!["low", "medium", "high"].includes(imageQuality)) {
        return res.status(500).json({ error: "Image quality configuration is invalid." });
      }
      const imageModel = process.env.OPENAI_IMAGE_MODEL || "gpt-image-1.5";
      form.append("model", imageModel);
      if (imageModel === "gpt-image-1.5") {
        form.append("input_fidelity", "high");
      }
      const editingInstructions = [
        "Understand the user's request in Arabic (including Egyptian colloquial Arabic), Modern Standard Arabic, or English.",
        "Interpret short prompts and single words as image-editing intents when reasonably clear: for example, 'غروب' means create a sunset atmosphere, 'سينمائي' means apply cinematic color and lighting, and 'بدلة' means change the visible outfit to a suitable formal suit.",
        "For a vague but actionable style word, apply a tasteful, coherent interpretation to the image instead of asking the user to write a technical prompt.",
        "For a request that genuinely cannot be inferred from the image or text, make the smallest reasonable edit rather than inventing unrelated objects or changing the subject.",
        "Create a polished, photorealistic result with coherent perspective, natural textures, clean edges, and consistent lighting.",
        "Preserve the person's recognizable identity, facial features, pose, and body proportions unless a permitted artistic transformation is explicitly requested.",
        "For outfit changes, replace the requested garments with realistic fully clothed fashion while preserving the person's identity and natural anatomy.",
        "Do not change anything outside the transparent editable area of the supplied mask; preserve all protected image content exactly.",
        "Blend edited pixels naturally with the original image."
      ].join(" ");
      form.append("prompt", editingInstructions + " User request: " + prompt);
      form.append("size", "auto");
      form.append("quality", imageQuality);
      form.append("output_format", "png");
      form.append(
        "image[]",
        new Blob([sourceFile.buffer], { type: sourceFile.mimetype }),
        "source-image"
      );
      form.append(
        "mask",
        new Blob([maskFile.buffer], { type: "image/png" }),
        "selection-mask.png"
      );

      const upstream = await fetch("https://api.openai.com/v1/images/edits", {
        method: "POST",
        headers: { Authorization: "Bearer " + process.env.OPENAI_API_KEY },
        body: form,
        signal: AbortSignal.timeout(110000)
      });

      if (!upstream.ok) {
        // Do not forward provider response bodies, which may contain internal details.
        return res.status(upstream.status === 429 ? 429 : 502).json({
          error: "The image provider could not complete this request."
        });
      }

      const payload = await upstream.json().catch(() => ({}));
      const encoded = payload?.data?.[0]?.b64_json;
      if (typeof encoded !== "string" || encoded.length === 0 || encoded.length > 28 * 1024 * 1024) {
        return res.status(502).json({ error: "Image provider returned an invalid image." });
      }
      const image = Buffer.from(encoded, "base64");
      if (!hasPngSignature(image) || image.length > 20 * 1024 * 1024) {
        return res.status(502).json({ error: "Image provider returned an invalid image." });
      }
      res.set("Content-Type", "image/png");
      res.set("Cache-Control", "no-store");
      res.set("X-Content-Type-Options", "nosniff");
      return res.status(200).send(image);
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
});
