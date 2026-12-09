# AI Photo Editor — Flutter iOS

AI Photo Editor is an iPhone-first photo editing and design app.

**Developed by Mostafa Mohamed**  
© 2026 Mostafa Mohamed. All rights reserved.

The developer credit is displayed in the app's About dialog. Public seller/developer names on app stores are controlled by the verified store developer account.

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
- Use natural-language AI editing in Arabic or English for either a brush-selected region or the entire image; full-image mode uses a fully transparent mask while regional mode preserves unselected pixels.

## AI image-editing backend

Arbitrary natural-language image generation/editing requires a trusted backend. The app does not embed a provider API key or client secret. It includes OIDC authorization-code + PKCE sign-in and stores access/refresh tokens using platform secure storage.

Configure these public client values in Codemagic environment variables:
- `AI_BACKEND_URL`: full HTTPS endpoint ending in `/image-edit`.
- `AI_AUTH_ISSUER`: exact HTTPS OIDC issuer.
- `AI_AUTH_CLIENT_ID`: native/public client ID (never a client secret).
- `AI_AUTH_REDIRECT_URI`: exact registered callback; default `com.prayerazan.aiphotoeditor:/oauthredirect`.
- `AI_AUTH_AUDIENCE`: required API audience/identifier; must exactly match backend `AUTH_AUDIENCE`.
- `AI_AUTH_SCOPES`: optional comma-separated scopes; default `openid,profile,email,offline_access`.

For Auth0, create an API using RS256 signing and use its exact Identifier as the audience. Create a Native application with no client secret, enable Authorization Code with PKCE, and enable the Refresh Token grant and API offline access if persistent sessions are required. Register the exact callback URI above in Allowed Callback URLs. On the server, configure `OPENAI_API_KEY` in the hosting secret manager plus matching `AUTH_ISSUER`, `AUTH_AUDIENCE`, and `AUTH_JWKS_URL`. Never put provider credentials, client secrets, or static backend passwords in Flutter, Dart defines, GitHub, or the IPA.

The app sends a multipart POST request containing the prompt, flattened PNG source image, transparent PNG selection mask, and short-lived OIDC bearer access token. The client verifies the response is a valid PNG and composites it through the selection alpha channel, so fully unselected pixels are copied from the original image rather than trusted to the image model. The mask must match the source dimensions. AI editing stays disabled until the client endpoint, client OIDC settings, deployed server, and server OIDC/provider secrets are correctly configured.

## Validation and iOS build

The repository includes unit tests for the local image processor and a widget smoke test for the home screen. The Codemagic workflow runs `flutter test`, analyzes the application and tests, generates a fresh iOS platform project because the previously committed Xcode project was incomplete, and builds an unsigned IPA. A successful build must be confirmed in the Codemagic build log; an unsigned IPA is not directly installable on a physical iPhone and still requires valid signing/provisioning.

## Remaining development

The built-in presets are starter canvases, not a full Canva template library. The design canvas now supports independently editable text and image overlays, with their positions and content saved in project metadata and flattened for export or AI requests. The included Node backend provides the authenticated server-side image-edit endpoint. A Render Blueprint is included at `render.yaml`; deploy it only after creating the Auth0 API and Native application, then add the provider and OIDC secrets in Render. Before public launch, configure shared rate limiting/quotas, monitoring, and billing controls. The current layer system is a foundation, not yet a complete Canva-grade layer stack with arbitrary vector shapes, masks, blend modes, and shape layers, masks, blend modes, and advanced selection/transform handles.


## Developer identity

- Product name: AI Photo Editor
- Developer display name: Mostafa Mohamed
- Copyright notice: © 2026 Mostafa Mohamed. All rights reserved.

These project credits do not replace the legal developer/seller identity configured in the Apple App Store or Google Play developer account.
