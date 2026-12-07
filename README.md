# AI Studio — Flutter iOS

AI Studio is an iPhone-first photo editing and design app.

## Current app capabilities

- Import an image from the iPhone photo library or camera.
- Open the manual editor powered by \`pro_image_editor\` for crop, drawing, text, stickers, and other supported editing tools.
- Save the edited image to the iPhone photo library.
- Generate starter canvases from built-in social post, story, and poster presets.
- Run offline image commands: brighten, darken, contrast, saturation, grayscale, sepia, invert colors, horizontal/vertical flip, and 90/180/270-degree rotation. CPU-heavy pixel processing runs through Flutter's background compute isolate to keep the UI responsive.
- Open a dedicated local filters sheet with one-tap effects, plus direct tools for crop/editing, text overlays, image compositing, and layer management.
- Start from thirteen built-in design formats: social post, story, poster, video cover, greeting card, product ad, podcast cover, invitation, menu, résumé, presentation, and discount promotion. Preset canvases use format-specific aspect ratios.
- Tune brightness, contrast, and saturation with a live preview before applying changes.
- Restore the imported image or design canvas and use undo/redo for recent edits.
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

## Validation and iOS build

The repository includes unit tests for the local image processor and a widget smoke test for the home screen. The Codemagic workflow runs `flutter test`, analyzes the application and tests, generates a fresh iOS platform project because the previously committed Xcode project was incomplete, and builds an unsigned IPA. A successful build must be confirmed in the Codemagic build log; an unsigned IPA is not directly installable on a physical iPhone and still requires valid signing/provisioning.

## Remaining development

The built-in presets are starter canvases, not a full Canva template library. The design canvas now supports independently editable text and image overlays, with their positions and content saved in project metadata and flattened for export or AI requests. The included Node backend provides a server-side image-edit endpoint; it still must be deployed with an eligible account owner's provider credentials and a public HTTPS URL before AI edits work in the iPhone app. The current layer system is a foundation, not yet a complete Canva-grade layer stack with arbitrary vector shapes, masks, blend modes, and shape layers, masks, blend modes, and advanced selection/transform handles.
