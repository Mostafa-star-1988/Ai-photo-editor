import { createRemoteJWKSet, jwtVerify } from "jose";

const MODEL = "@cf/black-forest-labs/flux-2-klein-4b";
const MAX_IMAGE_BYTES = 8 * 1024 * 1024;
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

function getPngDimensions(bytes) {
  if (bytes.length < 24 ||
      !PNG_SIGNATURE.every((byte, index) => bytes[index] === byte)) {
    return null;
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(8) !== 13) return null;
  const width = view.getUint32(16);
  const height = view.getUint32(20);
  if (!width || !height || width >= 512 || height >= 512) return null;
  return { width, height };
}

function modelDimension(value) {
  return Math.max(256, Math.min(1920, Math.round(value / 64) * 64));
}

function decodeBase64Image(value) {
  if (typeof value !== "string" || value.length < 16 || value.length > 28 * 1024 * 1024) {
    return null;
  }
  try {
    const binary = atob(value);
    if (binary.length < 16 || binary.length > 20 * 1024 * 1024) return null;
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    const isPng = bytes.length >= 8 &&
      PNG_SIGNATURE.every((byte, index) => bytes[index] === byte);
    const isJpeg = bytes.length >= 3 &&
      bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
    if (!isPng && !isJpeg) return null;
    return { bytes, contentType: isPng ? "image/png" : "image/jpeg" };
  } catch {
    return null;
  }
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
  if (contentLength > 10 * 1024 * 1024) {
    return json({ error: "The request is too large." }, 413);
  }

  const incoming = await request.formData();
  const prompt = String(incoming.get("prompt") || "").trim();
  const image = incoming.get("image");

  if (!prompt || prompt.length > 2000) {
    return json({ error: "Prompt is required and must be at most 2000 characters." }, 400);
  }
  if (!(image instanceof File) || image.type !== "image/png") {
    return json({ error: "A resized PNG reference image is required." }, 415);
  }
  if (image.size < 33 || image.size > MAX_IMAGE_BYTES) {
    return json({ error: "The reference image is empty or too large." }, 413);
  }

  const imageBytes = new Uint8Array(await image.arrayBuffer());
  const imageDimensions = getPngDimensions(imageBytes);
  if (!imageDimensions) {
    return json({
      error: "The reference PNG must be valid and both dimensions must be smaller than 512 pixels."
    }, 415);
  }

  const instructions = [
    "Edit the supplied reference image according to the user's request.",
    "Understand Arabic, Egyptian colloquial Arabic, Modern Standard Arabic, and English.",
    "Preserve the original subject, recognizable identity, composition, pose, and important details unless the user explicitly requests a change.",
    "Create a coherent, polished result with natural lighting, textures, perspective, and edges.",
    "Do not add unrelated objects or change parts of the scene without a reason in the user's request."
  ].join(" ");

  const modelForm = new FormData();
  modelForm.append("prompt", instructions + " User request: " + prompt);
  modelForm.append("input_image_0", image, "reference.png");
  // Keep the generated canvas close to the original reference aspect ratio.
  const outputScale = Math.min(
    2,
    1024 / Math.max(imageDimensions.width, imageDimensions.height)
  );
  const outputWidth = modelDimension(imageDimensions.width * outputScale);
  const outputHeight = modelDimension(imageDimensions.height * outputScale);
  modelForm.append("width", String(outputWidth));
  modelForm.append("height", String(outputHeight));

  const serializedForm = new Response(modelForm);
  const result = await env.AI.run(MODEL, {
    multipart: {
      body: serializedForm.body,
      contentType: serializedForm.headers.get("content-type")
    }
  });

  const generated = decodeBase64Image(result?.image);
  if (!generated) {
    return json({ error: "Cloudflare returned an unsupported image format." }, 502);
  }

  return new Response(generated.bytes, {
    status: 200,
    headers: {
      "Content-Type": generated.contentType,
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "Content-Length": String(generated.bytes.length)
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
