# AI Photo Editor — Cloudflare Worker backend

This is the Cloudflare Workers version of the authenticated image-edit API. It uses a Workers AI binding; no Cloudflare API token is stored in the repository, Worker source, or Flutter app.

## Cloudflare setup

1. In Cloudflare, open **Workers & Pages** and create a Worker named `ai-photo-editor-api`, or connect this repository using the `cloudflare-worker` directory as the project root.
2. Ensure the Worker has the Workers AI binding named **AI**. The checked-in `wrangler.jsonc` declares this binding.
3. Configure the Auth0 values from `wrangler.jsonc` as Worker variables if using dashboard deployment:
   - `AUTH_ISSUER`
   - `AUTH_AUDIENCE`
   - `AUTH_JWKS_URL`
4. Deploy the Worker. Its health endpoint is `/health`.
5. Set the Flutter build's `AI_BACKEND_URL` to the deployed Worker URL plus `/image-edit`.

## Authentication and secrets

The Worker verifies Auth0 access tokens with the tenant JWKS and requires the configured issuer and audience. The Workers AI binding is the credential path for model inference, so `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` are not required by this Worker.

Never put an API token, Auth0 client secret, or other private credential in Flutter, GitHub, or the Worker source. The previously created API token is not needed for this binding-based setup. Revoke it if it was exposed in a chat or otherwise shared.

## Image editing

- Route: `POST /image-edit`
- Content type: `multipart/form-data`
- Fields: `prompt`, `image` (PNG), and `mask` (PNG)
- Authorization: `Bearer <Auth0 access token>`
- Response: PNG bytes.
- The app's transparent mask pixels are treated as the editable region; protected pixels remain from the original.
- The source and mask must have identical dimensions and the mask must contain alpha.
- Current Worker implementation caps input images at 3 megapixels to stay within serverless memory limits.
- The model input is resized to less than 512x512 while retaining aspect ratio; the returned result is composited back into the selected area at the original dimensions.

## Usage and billing

Workers AI has a free daily allocation, but usage is metered and limits/pricing can change. Do not enable paid usage or add a payment method if the goal is no paid usage. Check the Cloudflare account's AI usage and billing settings before production use; do not assume that a free allocation by itself guarantees that overage cannot be billed.

## Local development

Install dependencies from this directory, then run `npm run dev`. Workers AI inference uses the remote Cloudflare service even during local development; do not run image-generation tests unless you have checked the account's free allocation and billing controls.

## Important

This worker has not yet been deployed or tested against a live Workers AI account. After deployment, verify `GET /health` reports `ai_enabled: true`, then test one authenticated image edit within the account's available allowance.
