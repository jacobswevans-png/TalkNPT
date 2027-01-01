# TalkNPT by BackAI

TalkNPT is BackAI's iOS AI assistant.

## Repository layout

- `Sources/TalkNPTApp.swift` — SwiftUI iOS app
- `project.yml` — XcodeGen project definition
- `codemagic.yaml` — Codemagic cloud iOS build workflow
- `backend/` — Node.js chat API

## Cloud iOS build

1. Connect this repository to Codemagic.
2. Add an App Store Connect API integration named `BackAI-ASC-Key`.
3. Confirm the bundle identifier is `com.backai.talknpt`.
4. Start the `talknpt-testflight` workflow.

An Apple Developer Program membership is required for TestFlight distribution.

## Backend

Deploy the `backend` directory as a Node.js web service. Set these server-side environment variables:

- `OPENAI_API_KEY` — provider API key (never put this in the iOS app or GitHub)
- `OPENAI_BASE_URL` — optional OpenAI-compatible chat completions endpoint
- `OPENAI_MODEL` — optional model name; defaults to `gpt-4o-mini`

The app's `chatURL` in `Sources/TalkNPTApp.swift` must be changed to the deployed HTTPS `/api/chat` URL.

The included IP rate limit is a basic safeguard, not production-grade authentication or abuse prevention. Do not publicly distribute the backend until proper user authentication, stronger rate limiting, monitoring, and spending limits are configured.
