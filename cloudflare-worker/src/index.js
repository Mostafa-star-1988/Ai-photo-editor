import { Buffer } from "node:buffer";
import { PNG } from "pngjs";
import { createRemoteJWKSet, jwtVerify } from "jose";

const MODEL = "@cf/black-forest-labs/flux-2-klein-4b";
const MAX_PIXELS = 3_000_000;
const PNG_SIGNATURE = [137, 80, 78, 71, 13, 10, 26, 10];
let cachedJwksUrl = "";
let cachedJwks;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff"
    }
  });
}

function hasPngSignature(bytes) {
  return bytes.length >= 33 && PNG_SIGNATURE.every((value, index) => bytes[index] === value);
}

function pngInfo(bytes) {
  if (!hasPngSignature(bytes)) return null;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(8) !== 13) return null;
  const width = view.getUint32(16);
  const height = view.getUint32(20);
  const colorType = bytes[25];
  if (!width || !height) return null;
  return { width, height, hasAlpha: colorType === 4 || colorType === 6 };
}

function getJwks(url) {
  if (cachedJwksUrl !== url || !cachedJwks) {
    cachedJwksUrl = url;
    cachedJwks = createRemoteJWKSet(new URL(url));
  }
  return cachedJwks;
}

async function authenticate(request, env) {
  const issuer = String(env.AUTH_ISSUER || "").trim();
  const audience = String(env.AUTH_AUDIENCE || "").trim();
  const jwksUrl = String(env.AUTH_JWKS_URL || "").trim();
  if (!issuer || !audience || !jwksUrl) {
    return { ok: false, status: 503, error: "AI authentication is not configured." };
  }

  const token = (request.headers.get("Authorization") || "")
    .match(/^Bearer ([A-Za-z0-9._~-]+)$/)?.[1];
  if (!token) return { ok: false, status: 401, error: "A valid sign-in token is required." };

  try {
    const result = await jwtVerify(token, getJwks(jwksUrl), {
      issuer,
      audience,
      algorithms: ["RS256", "ES256"]
    });
    if (!result.payload.sub) throw new Error("Missing token subject");
    return { ok: true, userId: result.payload.sub };
  } catch {
    return { ok: false, status: 401, error: "The sign-in token is invalid or expired." };
  }
}

function resizeRgba(source, sourceWidth, sourceHeight, targetWidth, targetHeight) {
  const output = Buffer.alloc(targetWidth * targetHeight * 4);
  for (let y = 0; y < targetHeight; y++) {
    const sourceY = Math.min(sourceHeight - 1, Math.floor(y * sourceHeight / targetHeight));
    for (let x = 0; x < targetWidth; x++) {
      const sourceX = Math.min(sourceWidth - 1, Math.floor(x * sourceWidth / targetWidth));
      const from = (sourceY * sourceWidth + sourceX) * 4;
      const to = (y * targetWidth + x) * 4;
      output[to] = source[from];
      output[to + 1] = source[from + 1];
      output[to + 2] = source[from + 2];
      output[to + 3] = source[from + 3];
    }
  }
  return output;
}

function roundedModelDimension(value) {
  return Math.max(256, Math.min(1920, Math.round(value / 64) * 64));
}

async function editImage(request, env, userId) {
  if (!env.AI || typeof env.AI.run !== "function") {
    return json({ error: "Cloudflare Workers AI binding is not configured." }, 503);
  }

  const contentType = request.headers.get("Content-Type") || "";
  if (!contentType.toLowerCase().startsWith("multipart/form-data;")) {
    return json({ error: "A multipart image-edit request is required." }, 400);
  }
  const contentLength = Number(request.headers.get("Content-Length") || "0");
  if (contentLength > 54 * 1024 * 1024) {
    return json({ error: "The request is too large." }, 413);
  }

  const incoming = await request.formData();
  const prompt = String(incoming.get("prompt") || "").trim();
  const image = incoming.get("image");
  const mask = incoming.get("mask");

  if (!prompt || prompt.length > 2000) {
    return json({ error: "Prompt is required and must be at most 2000 characters." }, 400);
  }
  if (!(image instanceof File) || !(mask instanceof File)) {
    return json({ error: "Both an image and a selection mask are required." }, 400);
  }
  if (image.type !== "image/png" || mask.type !== "image/png") {
    return json({ error: "The source image and selection mask must be PNG files." }, 415);
  }
  if (image.size > 50 * 1024 * 1024 || mask.size >= 4 * 1024 * 1024) {
    return json({ error: "The uploaded image or mask is too large." }, 413);
  }

  const [imageBytes, maskBytes] = await Promise.all([
    image.arrayBuffer(),
    mask.arrayBuffer()
  ]);
  const imageData = Buffer.from(imageBytes);
  const maskData = Buffer.from(maskBytes);
  const sourceInfo = pngInfo(imageData);
  const maskInfo = pngInfo(maskData);

  if (!sourceInfo || !maskInfo || !maskInfo.hasAlpha ||
      sourceInfo.width !== maskInfo.width ||
      sourceInfo.height !== maskInfo.height ||
      sourceInfo.width * sourceInfo.height > MAX_PIXELS) {
    return json({
      error: "The transparent PNG mask must match the source image dimensions. Images are limited to 3 megapixels."
    }, 400);
  }

  const source = PNG.sync.read(imageData);
  const selection = PNG.sync.read(maskData);
  const maxSide = 511;
  const scale = Math.min(1, maxSide / Math.max(source.width, source.height));
  const modelWidth = Math.max(1, Math.round(source.width * scale));
  const modelHeight = Math.max(1, Math.round(source.height * scale));
  const modelPixels = resizeRgba(source.data, source.width, source.height, modelWidth, modelHeight);
  const modelPng = PNG.sync.write({
    width: modelWidth,
    height: modelHeight,
    data: modelPixels
  });

  const instructions = [
    "Edit the supplied reference image according to the user's request.",
    "Understand Arabic, Egyptian colloquial Arabic, Modern Standard Arabic, and English.",
    "Preserve the original subject, recognizable identity, composition, pose, and important details unless the user explicitly requests a change.",
    "Create a coherent, polished result with natural lighting, textures, perspective, and edges.",
    "Do not add unrelated objects or change parts of the scene without a reason in the user's request.",
    "The server composites the generated result only inside the transparent editable area of the user's selection mask."
  ].join(" ");

  const modelForm = new FormData();
  modelForm.append("prompt", instructions + " User request: " + prompt);
  modelForm.append("input_image_0", new File([modelPng], "reference.png", { type: "image/png" }));
  modelForm.append("width", String(roundedModelDimension(modelWidth)));
  modelForm.append("height", String(roundedModelDimension(modelHeight)));

  const serializedForm = new Response(modelForm);
  const result = await env.AI.run(MODEL, {
    multipart: {
      body: serializedForm.body,
      contentType: serializedForm.headers.get("content-type")
    }
  });

  const encoded = result?.image;
  if (typeof encoded !== "string" || !encoded || encoded.length > 28 * 1024 * 1024) {
    return json({ error: "Cloudflare returned an invalid image." }, 502);
  }

  let generatedBytes;
  try {
    generatedBytes = Buffer.from(encoded, "base64");
    if (!pngInfo(generatedBytes)) throw new Error("Generated image is not PNG");
  } catch {
    return json({ error: "Cloudflare returned an unsupported image format." }, 502);
  }

  const generated = PNG.sync.read(generatedBytes);
  const generatedAtSource = resizeRgba(
    generated.data,
    generated.width,
    generated.height,
    source.width,
    source.height
  );

  // The app's mask uses transparent pixels for the editable area.
  // Blend generated pixels only where mask alpha is transparent.
  for (let i = 0; i < source.data.length; i += 4) {
    const editable = 1 - (selection.data[i + 3] / 255);
    if (editable <= 0) continue;
    source.data[i] = Math.round(source.data[i] * (1 - editable) + generatedAtSource[i] * editable);
    source.data[i + 1] = Math.round(source.data[i + 1] * (1 - editable) + generatedAtSource[i + 1] * editable);
    source.data[i + 2] = Math.round(source.data[i + 2] * (1 - editable) + generatedAtSource[i + 2] * editable);
    source.data[i + 3] = 255;
  }

  const finalPng = PNG.sync.write(source);
  return new Response(finalPng, {
    status: 200,
    headers: {
      "Content-Type": "image/png",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "Content-Length": String(finalPng.length)
    }
  });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "GET" &&
        (url.pathname === "/" || url.pathname === "/health" || url.pathname === "/health/")) {
      const authReady = Boolean(env.AUTH_ISSUER && env.AUTH_AUDIENCE && env.AUTH_JWKS_URL);
      return json({
        status: "ok",
        ai_enabled: authReady && Boolean(env.AI && typeof env.AI.run === "function"),
        provider: "cloudflare-workers-ai"
      });
    }

    if (url.pathname !== "/image-edit") return json({ error: "Not found." }, 404);
    if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);

    const auth = await authenticate(request, env);
    if (!auth.ok) return json({ error: auth.error }, auth.status);

    if (env.AI_RATE_LIMITER) {
      try {
        const limit = await env.AI_RATE_LIMITER.limit({ key: auth.userId });
        if (!limit.success) {
          return json({ error: "Too many image-edit requests. Try again later." }, 429);
        }
      } catch {
        return json({ error: "Request protection is temporarily unavailable." }, 503);
      }
    }

    try {
      return await editImage(request, env, auth.userId);
    } catch (error) {
      const timedOut = error?.name === "TimeoutError" || error?.name === "AbortError";
      return json({
        error: timedOut
          ? "Image provider timed out. Please try again."
          : "Image editing failed. Please try again later."
      }, timedOut ? 504 : 502);
    }
  }
};
