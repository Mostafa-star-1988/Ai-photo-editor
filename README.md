# AI Studio — Flutter iOS

AI Studio is an iPhone-first photo editing and design app.

## Current app capabilities

- Import an image from the iPhone photo library or camera.
- Open the manual editor powered by \`pro_image_editor\`.
- Export the edited image to the photo library.
- Generate starter canvases from built-in social post, story, and poster presets.
- Use the command box for local actions: opening the editor, opening templates, importing an image, and saving.

## AI image-editing backend

The app does not embed a provider API key. Configure a trusted HTTPS backend URL at build time:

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

The preset designs are starter canvases, not a full Canva template library. The manual editor provides the current editing surface. Advanced layer-based project persistence, richer templates, and provider-specific generative AI remain future development work.
