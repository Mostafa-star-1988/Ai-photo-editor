import express from "express";
import multer from "multer";
import helmet from "helmet";
import rateLimit from "express-rate-limit";

const app = express();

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

app.disable("x-powered-by");
app.use(helmet());
app.use(rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 8,
  standardHeaders: "draft-7",
  legacyHeaders: false,
  message: { error: "Too many image-edit requests. Try again later." }
}));

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024, files: 1 },
  fileFilter: (_req, file, callback) => {
    const allowed = ["image/jpeg", "image/png", "image/webp"];
    callback(allowed.includes(file.mimetype) ? null : new Error("Unsupported image type"), allowed.includes(file.mimetype));
  }
});

app.get("/health", (_req, res) => res.json({ status: "ok" }));

app.post("/image-edit", upload.single("image"), async (req, res) => {
  try {
    if (!process.env.OPENAI_API_KEY) {
      return res.status(503).json({ error: "Image editing provider is not configured." });
    }
    const prompt = String(req.body.prompt || "").trim();
    if (!prompt || prompt.length > 2000) {
      return res.status(400).json({ error: "Prompt is required and must be at most 2000 characters." });
    }
    if (!req.file) {
      return res.status(400).json({ error: "An image file is required." });
    }
    if (!hasValidImageSignature(req.file.buffer, req.file.mimetype)) {
      return res.status(415).json({ error: "Image content does not match its declared file type." });
    }

    const form = new FormData();
    form.append("model", process.env.OPENAI_IMAGE_MODEL || "gpt-image-1.5");
    form.append("prompt", prompt);
    form.append("size", "1024x1024");
    form.append("quality", "medium");
    form.append("output_format", "png");
    form.append(
      "image[]",
      new Blob([req.file.buffer], { type: req.file.mimetype }),
      req.file.originalname || "source-image"
    );

    const upstream = await fetch("https://api.openai.com/v1/images/edits", {
      method: "POST",
      headers: { Authorization: "Bearer " + process.env.OPENAI_API_KEY },
      body: form,
      signal: AbortSignal.timeout(110000)
    });

    const payload = await upstream.json().catch(() => ({}));
    if (!upstream.ok) {
      const detail = payload?.error?.message || "Image provider request failed.";
      return res.status(upstream.status >= 500 ? 502 : upstream.status).json({
        error: String(detail).slice(0, 400)
      });
    }

    const encoded = payload?.data?.[0]?.b64_json;
    if (typeof encoded !== "string" || encoded.length === 0) {
      return res.status(502).json({ error: "Image provider returned no image data." });
    }
    const image = Buffer.from(encoded, "base64");
    if (image.length === 0 || image.length > 20 * 1024 * 1024) {
      return res.status(502).json({ error: "Image provider returned an invalid image." });
    }
    res.set("Content-Type", "image/png");
    res.set("Cache-Control", "no-store");
    return res.status(200).send(image);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected server error";
    console.error("Image edit request failed:", message);
    return res.status(500).json({ error: "Image editing failed. Please try again later." });
  }
});

app.use((error, _req, res, _next) => {
  const status = error instanceof multer.MulterError ? 413 : 400;
  res.status(status).json({ error: String(error.message || "Invalid request").slice(0, 300) });
});

const port = Number(process.env.PORT || 8080);
app.listen(port, "0.0.0.0", () => {
  console.log("AI Studio image backend listening on " + port);
});
