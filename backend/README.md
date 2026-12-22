# AI Studio image-edit backend

This service proxies authenticated image-edit requests to Cloudflare Workers AI. Cloudflare credentials stay on the server and are never shipped in the mobile app.

## Required server configuration

- `CLOUDFLARE_ACCOUNT_ID`: Cloudflare account ID used by the Workers AI REST API.
- `CLOUDFLARE_API_TOKEN`: restricted API token with Workers AI access, stored only in the hosting provider's secret manager.
- `CLOUDFLARE_IMAGE_MODEL`: optional; defaults to `@cf/black-forest-labs/flux-2-klein-4b`.
- `AUTH_ISSUER`: exact issuer URL of your OIDC identity provider.
- `AUTH_AUDIENCE`: audience expected in access tokens issued for this backend.
- `AUTH_JWKS_URL`: HTTPS URL of the identity provider's JSON Web Key Set.
- `PORT`: optional port; defaults to `8080`.
- `TRUST_PROXY_HOPS`: exact number of trusted reverse proxies in front of the service.
- `AI_RATE_LIMIT` and `AI_RATE_WINDOW_MS`: optional per-IP request limit settings.

The AI endpoint returns `503` until OIDC and Cloudflare configuration are valid. It requires a valid, unexpired OIDC bearer access token with the configured issuer and audience. Tokens are verified against the provider JWKS.

## Image editing behavior and model limits

The backend uses FLUX.2 [klein] 4B through the Workers AI REST API. The model accepts reference images smaller than 512x512 pixels and supports up to four reference images. This integration sends one reference image and resizes it while preserving aspect ratio. The model generates a new image from the prompt and reference; it does not accept a selection mask directly.

To retain the app's selected-area behavior, the backend composites the generated result over the original image using the transparent area of the supplied PNG mask as the editable region. This keeps unselected pixels from the original image. Since the model sees a resized reference, edits may be less precise than a dedicated inpainting model, and selected-area boundaries may need testing and refinement.

The client sends `POST /image-edit` as multipart form data with `prompt`, `image`, and `mask`, plus the OIDC bearer token. The endpoint returns PNG bytes.

## Client integration

The Flutter app uses an OIDC authorization-code + PKCE client. It stores access and refresh tokens in platform secure storage and attaches the access token as a bearer token to AI requests. Configure these public client values in the mobile build environment:

- `AI_AUTH_ISSUER`: exact HTTPS issuer URL.
- `AI_AUTH_CLIENT_ID`: native/public client ID; do not configure a client secret.
- `AI_AUTH_REDIRECT_URI`: exact registered callback; default is `com.mostafastar.aiphotoeditor:/oauthredirect`.
- `AI_AUTH_AUDIENCE`: must exactly match backend `AUTH_AUDIENCE`.
- `AI_AUTH_SCOPES`: optional comma-separated scopes; default is `openid,profile,email,offline_access`.

Never put a client secret, Cloudflare API token, or other provider secret in Flutter, Dart defines, GitHub, or the app package. An eligible adult account owner should manage provider accounts and credentials.

## Auth0 + Render setup

1. Register `com.mostafastar.aiphotoeditor:/oauthredirect` as an Allowed Callback URL.
2. Use the Auth0 API Identifier for both `AI_AUTH_AUDIENCE` and `AUTH_AUDIENCE). Use the exact issuer for `AI_AUTH_ISSUER` and `AUTH_ISSUER`; copy `jwks_uri` from the tenant's OIDC discovery document for `AUTH_JWKS_URL`.
3. Set `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` in Render Environment. Keep the token private.
4. Verify `/health` returns `status: ok` and `ai_enabled: true`.
5. Set the actual HTTPS `/image-edit` URL as `AI_BACKEND_URL` in the mobile build environment.

The Render Blueprint uses a free web-service plan by default; free services may sleep. Workers AI has a limited free daily allocation; check Cloudflare's current pricing and usage dashboard. Do not enable paid usage or add a payment method if you want to stay on a no-payment setup.

## Image validation and limits

- Source image must be PNG; source and mask dimensions must match.
- Mask must be a PNG with an alpha channel, smaller than 4 MB, with transparent pixels over the selected/editable region.
- Maximum upload size: 50 MB per file.
- Decoded images are limited to 16 megapixels.
- Prompt length: 1–2000 characters.
- Basic in-memory per-IP rate limiting is enabled; it is not shared between instances and is not a substitute for distributed rate limiting, per-user quotas, or abuse monitoring.

## Local development

Requires Node.js 20 or newer.

```sh
npm install
CLOUDFLARE_ACCOUNT_ID=... CLOUDFLARE_API_TOKEN=... npm start
```

For local development, production HTTPS enforcement is disabled when `NODE_ENV` is not `production`. Configure HTTPS at the hosting provider for every deployed environment.

## Container deployment

Build from the repository root:

```sh
docker build -f backend/Dockerfile -t ai-studio-backend ./backend
docker run --rm -p 8080:8080 \
  -e CLOUDFLARE_ACCOUNT_ID \
  -e CLOUDFLARE_API_TOKEN \
  -e AUTH_ISSUER \
  -e AUTH_AUDIENCE \
  -e AUTH_JWKS_URL \
  ai-studio-backend
```
