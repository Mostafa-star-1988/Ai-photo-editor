# AI Studio — Flutter iOS

AI Studio is an iPhone-first photo editing and design app.

## Current app capabilities

- Import an image from the iPhone photo library or camera.
- Open the manual editor powered by \`pro_image_editor\` for crop, drawing, text, stickers, and other supported editing tools.
- Save the edited image to the iPhone photo library.
- Generate starter canvases from built-in social post, story, and poster presets.
- Run a small set of offline image commands: brighten, darken, contrast, saturation, grayscale, sepia, horizontal flip, and 90-degree rotation.
- Use the command box for local actions such as opening the editor, opening templates, importing an image, saving, and supported offline adjustments.

## AI image-editing backend

Arbitrary natural-language image generation/editing requires a trusted backend. The app does not embed a provider API key. Configure the backend URL at build time:

\`\`\`bash
flutter build ios --release --no-codesign --dart-define=AI_BACKEND_URL=https://YOUR_BACKEND_HOST/image-edit
\`\`\`

The app sends a multipart POST request containing:
- \`prompt\`: the user's natural-language editing instruction.
- \`image\`: the source image bytes.

A successful backend response must return the resulting image bytes directly with an image content type such as \`image/png\` or \`image/jpeg\`. Non-2xx responses are surfaced as errors.

Keep provider credentials server-side. Validate uploads, enforce file-size limits, authenticate/rate-limit requests, and do not retain user images without consent. Do not point the production app at an untrusted test endpoint.

## iOS build

Codemagic creates a fresh iOS platform project because the previously committed Xcode project was incomplete. The workflow builds an unsigned IPA; installing it on a physical iPhone still requires a valid signing/provisioning method.

## Remaining development

The built-in presets are starter canvases, not a full Canva template library. The manual editor provides the current editing surface; advanced editable multi-layer project persistence, richer templates, background removal provider integration, and provider-specific generative AI remain further development work.
