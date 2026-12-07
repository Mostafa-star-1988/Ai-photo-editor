import { createRemoteJWKSet, jwtVerify } from "jose";

let jwksUrlCached = "";
let jwksCached;
const PNG = [137, 80, 78, 71, 13, 10, 26, 10];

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

function pngInfo(bytes) {
  if (!bytes || bytes.length < 33 || !PNG.every((v, i) => bytes[i] === v)) return null;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint32(8) !== 13) return null;
  const width = view.getUint32(16);
  const height = view.getUint32(20);
  const colorType = bytes[25];
  if (!width || !height) return null;
  return { width, height, hasAlpha: colorType === 4 || colorType === 6 };
}

function getJwks(url) {
  if (jwksUrlCached !== url || !jwksCached) {
    jwksUrlCached = url;
    jwksCached = createRemoteJWKSet(new URL(url));
  }
  return jwksCached;
}

async function authenticate(request, env) {
  const issuer = (env.AUTH_ISSUER || "").trim();
  const audience = (env.AUTH_AUDIENCE || "").trim();
  const jwksUrl = (env.AUTH_JWKS_URL || "").trim();
  if (!issuer || !audience || !jwksUrl) {
    return { ok: false, status: 503, error: "AI authentication is not configured." };
  }
  try {
    const jwks = getJwks(jwksUrl);
    const token = (request.headers.get("Authorization") || "").match(/^Bearer ([A-Za-z0-9._~-]+)$/)?.[1];
    if (!token) return { ok: false, status: 401, error: "A valid sign-in token is required." };
    const result = await jwtVerify(token, jwks, {
      issuer, audience, algorithms: ["RS256", "ES256"]
    });
    if (!result.payload.sub) throw new Error("Invalid subject");
    return { ok: true, userId: result.payload.sub };
  } catch {
    return { ok: false, status: 401, error: "The sign-in token is invalid or expired." };
  }
}

const instructions = [
  "Understand the user's request in Arabic, including Egyptian colloquial Arabic, Modern Standard Arabic, or English.",
  "Interpret short prompts and single words as image-editing intents when reasonably clear. For example, غروب means create a sunset atmosphere, سينمائي means apply cinematic color and lighting, and بدلة means change the visible outfit to a suitable formal suit.",
  "For a vague but actionable style word, apply a tasteful, coherent interpretation instead of asking for technical details.",
  "Create a polished, photorealistic result with coherent perspective, natural textures, clean edges, and consistent lighting.",
  "Preserve the person's recognizable identity, facial features, pose, and body proportions unless a permitted artistic transformation is explicitly requested.",
  "Do not change anything outside the transparent editable area of the supplied mask; preserve protected image content exactly.",
  "Blend edited pixels naturally with the original image."
].join(" ");

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === "GET" && (url.pathname === "/" || url.pathname === "/health" || url.pathname === "/health/")) {
      const authReady = Boolean(env.AUTH_ISSUER && env.AUTH_AUDIENCE && env.AUTH_JWKS_URL);
      return json({ status: "ok", ai_enabled: authReady && Boolean(env.OPENAI_API_KEY) });
    }
    if (url.pathname !== "/image-edit") return json({ error: "Not found." }, 404);
    if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
    if (!env.OPENAI_API_KEY) return json({ error: "Image editing provider is not configured." }, 503);

    const type = request.headers.get("Content-Type") || "";
    if (!type.toLowerCase().startsWith("multipart/form-data;")) {
      return json({ error: "A multipart image-edit request is required." }, 400);
    }
    const length = Number(request.headers.get("Content-Length") || "0");
    if (length > 54 * 1024 * 1024) return json({ error: "The request is too large." }, 413);

    const auth = await authenticate(request, env);
    if (!auth.ok) return json({ error: auth.error }, auth.status);

    if (env.AI_RATE_LIMITER) {
      try {
        const limit = await env.AI_RATE_LIMITER.limit({ key: auth.userId });
        if (!limit.success) return json({ error: "Too many image-edit requests. Try again later." }, 429);
      } catch {
        return json({ error: "Request protection is temporarily unavailable." }, 503);
      }
    }

    try {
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
      const [imageBytes, maskBytes] = await Promise.all([image.arrayBuffer(), mask.arrayBuffer()]);
      const sourceInfo = pngInfo(new Uint8Array(imageBytes));
      const maskInfo = pngInfo(new Uint8Array(maskBytes));
      if (!sourceInfo || !maskInfo || !maskInfo.hasAlpha ||
          sourceInfo.width !== maskInfo.width || sourceInfo.height !== maskInfo.height ||
          sourceInfo.width * sourceInfo.height > 16777216) {
        return json({ error: "The transparent PNG mask must match the source image dimensions." }, 400);
      }

      const model = env.OPENAI_IMAGE_MODEL || "gpt-image-1.5";
      const quality = ["low", "medium", "high"].includes(env.OPENAI_IMAGE_QUALITY)
        ? env.OPENAI_IMAGE_QUALITY : "high";
      const form = new FormData();
      form.append("model", model);
      if (model === "gpt-image-1.5") form.append("input_fidelity", "high");
      form.append("prompt", instructions + " User request: " + prompt);
      form.append("size", "auto");
      form.append("quality", quality);
      form.append("output_format", "png");
      form.append("image[]", new File([imageBytes], "source-image.png", { type: "image/png" }));
      form.append("mask", new File([maskBytes], "selection-mask.png", { type: "image/png" }));

      const upstream = await fetch("https://api.openai.com/v1/images/edits", {
        method: "POST",
        headers: { Authorization: "Bearer " + env.OPENAI_API_KEY },
        body: form,
        signal: AbortSignal.timeout(110000)
      });
      if (!upstream.ok) {
        const status = upstream.status === 429 ? 429 : 502;
        await upstream.body?.cancel();
        return json({ error: "The image provider could not complete this request." }, status);
      }

      const payload = await upstream.json().catch(() => null);
      const encoded = payload?.data?.[0]?.b64_json;
      if (typeof encoded !== "string" || !encoded || encoded.length > 28 * 1024 * 1024) {
        return json({ error: "Image provider returned an invalid image." }, 502);
      }
      const binary = atob(encoded);
      if (binary.length > 20 * 1024 * 1024) return json({ error: "Generated image is too large." }, 502);
      const output = new Uint8Array(binary.length);
      for (let i = 0; i < binary.length; i++) output[i] = binary.charCodeAt(i);
      if (!pngInfo(output)) return json({ error: "Image provider returned an invalid PNG." }, 502);

      return new Response(output, {
        status: 200,
        headers: {
          "Content-Type": "image/png",
          "Cache-Control": "no-store",
          "X-Content-Type-Options": "nosniff"
        }
      });
    } catch (error) {
      const timedOut = error?.name === "TimeoutError" || error?.name === "AbortError";
      return json({
        error: timedOut ? "Image provider timed out. Please try again." : "Image editing failed. Please try again later."
      }, timedOut ? 504 : 502);
    }
  }
};
