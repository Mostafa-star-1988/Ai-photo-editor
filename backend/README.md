# AI Studio image-edit backend

This service proxies image-edit requests to the OpenAI Images API. The provider API key stays on the server and is never shipped in the iOS app.

## Required server configuration

- `OPENAI_API_KEY`: provider key stored only in the hosting provider's secret manager.
- `AUTH_ISSUER`: exact issuer URL of your OIDC identity provider.
- `AUTH_AUDIENCE`: audience expected in access tokens issued for this backend.
- `AUTH_JWKS_URL`: HTTPS URL of the identity provider's JSON Web Key Set.
- `OPENAI_IMAGE_MODEL`: optional model override; defaults to `gpt-image-1.5`.
- `OPENAI_IMAGE_QUALITY`: optional `low`, `medium`, or `high`; defaults to `high`.
- `PORT`: optional port; defaults to `8080`.
- `TRUST_PROXY_HOPS`: set only to the exact number of trusted reverse proxies in front of the service; defaults to `0`.
- `AI_RATE_LIMIT` and `AI_RATE_WINDOW_MS`: optional per-IP request limit settings.

The AI endpoint intentionally returns `503` until all three OIDC settings are valid. It then requires a valid, unexpired OIDC bearer access token with the configured issuer and audience. Tokens are verified against the provider JWKS; the backend does not accept a shared secret embedded in the mobile app.

## Client integration requirement

The Flutter app now includes a provider-neutral OIDC authorization-code + PKCE client using AppAuth. It stores access and refresh tokens in platform secure storage and attaches the access token as a bearer token to AI requests. Configure the following build-time values in Codemagic (these are public client configuration, not secrets):

- `AI_AUTH_ISSUER`: exact HTTPS issuer URL.
- `AI_AUTH_CLIENT_ID`: native/public client ID registered with your identity provider; do not configure a client secret.
- `AI_AUTH_REDIRECT_URI`: exact registered callback; default is `com.mostafastar.aiphotoeditor:/oauthredirect`.
- `AI_AUTH_AUDIENCE`: required API audience/identifier requested from the identity provider. It must exactly match backend `AUTH_AUDIENCE`.
- `AI_AUTH_SCOPES`: optional comma-separated scopes; default is `openid,profile,email,offline_access`.

Register the exact redirect URI with the identity provider and enable authorization-code flow with PKCE for a native/public client. For Auth0, create an API with RS256 signing and use its exact Identifier as the audience. Create a Native application with no client secret, enable Authorization Code with PKCE, and enable Refresh Token grant plus API offline access if persistent sessions are required. Use the exact issuer and JWKS URI from the tenant's OIDC discovery document. The app uses the custom URL scheme in its generated iOS Info.plist. The backend must be configured with matching `AUTH_ISSUER`, `AUTH_AUDIENCE`, and `AUTH_JWKS_URL`. Never put a client secret, static backend password, or provider API key in Flutter, Dart defines, GitHub, or the IPA. The identity-provider tenant and any paid provider account must be managed by an eligible account owner.

## Auth0 + Render setup

1. An eligible adult account owner creates the Auth0 tenant, an API using RS256, and a Native application. Do not create or embed a client secret in the app.
2. Register `com.mostafastar.aiphotoeditor:/oauthredirect` as an Allowed Callback URL.
3. Use the Auth0 API Identifier for both `AI_AUTH_AUDIENCE` (Codemagic) and `AUTH_AUDIENCE` (Render). Use the exact issuer for `AI_AUTH_ISSUER` and `AUTH_ISSUER`; copy `jwks_uri` from the tenant's OIDC discovery document for `AUTH_JWKS_URL`.
4. Create a Render Blueprint from the repository's root-level `render.yaml`. It creates the Docker web service and configures the `/health` check.
5. Enter `OPENAI_API_KEY`, `AUTH_ISSUER`, `AUTH_AUDIENCE`, and `AUTH_JWKS_URL` as Render environment secrets. Never commit these values to GitHub or put them in the iOS app.
6. After deployment, verify `/health` returns `status: ok` and `ai_enabled: true`. Then set the actual HTTPS `/image-edit` URL as `AI_BACKEND_URL` in Codemagic.

The Render Blueprint uses a free web-service plan by default; free services may sleep and are not a suitable guarantee for production latency or availability. The backend currently uses an in-memory per-IP rate limiter; add shared rate limiting, per-user quotas, monitoring, and spend controls before public release.

## Request contract

- Health: `GET /health` (returns service status and whether AI configuration is enabled; no credentials or secrets).
- Edit: `POST /image-edit` as multipart form data with `prompt`, `image`, and `mask` fields, plus the OIDC bearer token. The endpoint returns PNG bytes.
- The mobile client normalizes the flattened source to PNG before creating the selection mask. The source PNG and mask must have identical pixel dimensions; the mask must contain an alpha channel, be smaller than 4 MB, and have transparent pixels over the selected region.
- Maximum source upload size: 50 MB. The server also limits decoded images to 16 megapixels.
- Prompt length: 1–2000 characters.
- The endpoint has a basic in-memory per-IP rate limit. It is not shared between instances and is not a substitute for distributed rate limiting, per-user quotas, abuse monitoring, or billing limits.

## Local development

Requires Node.js 20 or newer.

```sh
npm install
OPENAI_API_KEY=... npm start
```

For local development, production HTTPS enforcement is disabled when `NODE_ENV` is not `production`. Configure HTTPS at the hosting provider for every deployed environment. In production, the app rejects requests that do not arrive over HTTPS. If TLS terminates at a reverse proxy, configure `TRUST_PROXY_HOPS` accurately and ensure the proxy overwrites forwarded-protocol headers.

## Deployment checklist

1. Configure the OIDC issuer, audience, and JWKS URL from the chosen identity provider.
2. Register the native app callback URI and configure OIDC authorization-code flow with PKCE.
3. Configure the provider key in the host's secret manager, never in source or the mobile app.
4. Use HTTPS and correctly configure trusted proxy hops.
5. Replace the in-memory rate limiter with a shared store and implement per-user quotas and abuse monitoring before public launch.
6. Test a PNG image and same-size transparent PNG mask with the chosen provider/model, then review the generated result.

Do not expose this paid-provider endpoint publicly until authentication, shared rate limiting, quotas, monitoring, and billing controls are configured.

## Container deployment

Build from the repository root:

```sh
docker build -f backend/Dockerfile -t ai-studio-backend ./backend
docker run --rm -p 8080:8080 \
  -e OPENAI_API_KEY \
  -e AUTH_ISSUER \
  -e AUTH_AUDIENCE \
  -e AUTH_JWKS_URL \
  ai-studio-backend
```
