# AI Studio image-edit backend

A small Node.js service that accepts the app's multipart request and calls the OpenAI image-edit endpoint. The provider API key stays on the server and is never shipped in the iOS app.

## Environment

- \`OPENAI_API_KEY\`: secret provider key, configured only in the hosting provider's secret environment settings.
- \`OPENAI_IMAGE_MODEL\`: optional model override; defaults to \`gpt-image-2.6-sunburst\`.
- \`PORT\`: optional hosting port; defaults to \`8080\`.

## Run locally

Requires Node.js 20 or newer.

\`\`\`sh
npm install
OPENAI_API_KEY=your-server-side-key npm start
\`\`\`

Health check: \`GET /health\`

Image edit: \`POST /image-edit\` as multipart form data with \`prompt\` and \`image\` fields. The endpoint returns PNG bytes.

## Security and production notes

- The service limits uploads to 10 MB and accepts JPEG, PNG, and WebP only.
- A basic per-IP rate limit is enabled. It is in-memory and is not a substitute for a shared rate limiter, authenticated user sessions, quotas, abuse monitoring, and billing limits in production.
- Configure HTTPS at the hosting provider. Never commit \`.env\` files or provider credentials.
- Only use images you have permission to upload. Tell users when their images are sent to a third-party provider.
- The provider account and any paid usage must be configured and managed by an eligible adult/account owner. Do not put provider credentials in the mobile app.
