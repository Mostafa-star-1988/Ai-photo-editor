# AI Studio image-edit backend

This service proxies image-edit requests to the OpenAI Images API. The provider API key stays on the server and is never shipped in the iOS app.

## Required server configuration

- `OPENAI_API_KEY`: provider key stored only in the hosting provider's secret manager.
- `AUTH_ISSUER`: exact issuer URL of your OIDC identity provider.
- `AUTH_AUDIENCE`: audience expected in access tokens issued for this backend.
- `AUTH_JWKS_URL`: HTTPS URL of the identity provider's JSON Web Key Set.
- `OPENAI_IMAGE_MODEL`: optional model override; defaults to `gpt-image-1.5`.
- `PORT`: optional port; defaults to `8080`.
- `TRUST_PROXY_HOPS`: set only to the exact number of trusted reverse proxies in front of the service; defaults to `0`.
- `AI_RATE_LIMIT` and `AI_RATE_WINDOW_MS`: optional per-IP request limit settings.

The AI endpoint intentionally returns `503` until all three OIDC settings are valid. It then requires a valid, unexpired OIDC bearer access token with the configured issuer and audience. Tokens are verified against the provider JWKS; the backend does not accept a shared secret embedded in the mobile app.

## Client integration requirement

The Flutter app currently sends the multipart image request without an OIDC access token. Therefore, AI editing will remain unavailable until a real sign-in flow is integrated and the client attaches its short-lived access token as:

```http
Authorization: Bearer <OIDC_ACCESS_TOKEN>
```

Do not work around this by putting a static API key, client secret, or shared backend password in Flutter, Dart defines, GitHub, or the IPA. Mobile applications are public clients and embedded secrets can be extracted. Choose an OIDC provider and configure its native/mobile authorization-code flow with PKCE before enabling the AI endpoint. The identity provider configuration and any paid provider account must be managed by an eligible account owner.

## Request contract

- Health: `GET /health` (returns service status and whether AI configuration is enabled; no credentials or secrets).
- Edit: `POST /image-edit` as multipart form data with `prompt` and `image` fields, plus the OIDC bearer token. The endpoint returns PNG bytes.
- Accepted image types: JPEG, PNG, and WebP. Maximum upload size: 10 MB.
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
2. Integrate OIDC authorization-code flow with PKCE in the Flutter app and attach short-lived access tokens to AI requests.
3. Configure the provider key in the host's secret manager, never in source or the mobile app.
4. Use HTTPS and correctly configure trusted proxy hops.
5. Replace the in-memory rate limiter with a shared store and implement per-user quotas and abuse monitoring before public launch.
6. Confirm image upload disclosure and user consent in the app.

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
