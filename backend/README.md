# AI Studio image-edit backend

A small Node.js service that accepts the app's multipart request and calls the OpenAI image-edit endpoint. The provider API key stays on the server and is never shipped in the iOS app.

## Environment

- `OPENAI_API_KEY`: secret provider key, configured only in the hosting provider's secret environment settings.
- `OPENAI_IMAGE_MODEL`: optional model override; defaults to `gpt-image-1.5`; check your provider account's model access before deployment.
- `PORT`: optional hosting port; defaults to `8080`.

## Run locally

Requires Node.js 20 or newer.

```sh
npm install
OPENAI_API_KEY=your-server-side-key npm start
```

Health check: `GET /health`

Image edit: `POST /image-edit` as multipart form data with `prompt` and `image` fields. The endpoint returns PNG bytes. The app must use the full URL ending in `/image-edit` as `AI_BACKEND_URL`.

## Security and production notes

- The service limits uploads to 10 MB and accepts JPEG, PNG, and WebP only.
- A basic per-IP rate limit is enabled. It is in-memory and is not a substitute for a shared rate limiter, authenticated user sessions, quotas, abuse monitoring, and billing limits in production.
- Configure HTTPS at the hosting provider. Never commit `.env` files or provider credentials.
- Only use images you have permission to upload. Tell users when their images are sent to a third-party provider.
- The provider account and any paid usage must be configured and managed by an eligible adult/account owner. Do not put provider credentials in the mobile app.


## Container deployment

Build the image from the repository root:

```sh
docker build -f backend/Dockerfile -t ai-studio-backend ./backend
docker run --rm -p 8080:8080 \
  -e OPENAI_API_KEY \
  -e OPENAI_IMAGE_MODEL=gpt-image-1.5 \
  ai-studio-backend
```

Set `OPENAI_API_KEY` as a secret in the hosting provider. Do not put it in the Docker image, source files, mobile app, or Git history. Configure HTTPS, user authentication, shared rate limiting, quotas, and abuse monitoring before enabling this endpoint for public use. The included in-memory rate limiter is only a basic safeguard and is not shared between multiple server instances. Do not expose an unauthenticated endpoint backed by a paid API key.
