# Privacy policy – Glasses Claude (WhatsApp bridge)

Last updated: 2026-12-23

Glasses Claude is a private, single-user tool. It connects one WhatsApp test number to the Anthropic API so
that its owner can ask questions by message and receive a short answer. It is not offered to the public.

## What is processed

- The text or photo of a WhatsApp message that the owner sends to the bridge number, and the sender's phone number.
- The answer that is sent back.

## How it is used

- The message is forwarded to the Anthropic API to produce an answer, and the answer is sent back through the
  WhatsApp Cloud API. Messages from any other phone number are ignored and not forwarded.
- Nothing is stored by the bridge: no database, no message history. Cloudflare keeps short-lived technical
  request logs (no message content is logged by the bridge).
- No data is sold, shared for advertising, or used for any other purpose.

## Third parties

- Meta (WhatsApp Cloud API) – delivers the messages.
- Cloudflare (Workers) – runs the bridge.
- Anthropic (Claude API) – produces the answer.

Each of them handles the data under its own privacy policy.

## Deletion and contact

Because nothing is stored by the bridge, there is nothing to delete on its side. Questions and requests:
open an issue at https://github.com/korgid/RayBanClaude/issues
