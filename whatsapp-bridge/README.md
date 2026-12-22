# Glasses → "Hey Meta" → WhatsApp → Claude

Ask Claude with nothing but the glasses' own wake word:

> "Hey Meta, send a message to **Claude** on WhatsApp: what does ppm mean?"

The glasses send the message to a WhatsApp number whose webhook is this Cloudflare Worker. The Worker asks
Claude and replies on WhatsApp; Meta AI reads the reply aloud. A photo ("Hey Meta, take a photo and send it to
Claude") is described the same way. Nothing runs on a PC.

Experimental. It was checked against mocked WhatsApp and Claude endpoints only – not yet with real glasses.

## Limits

- One question, one short answer (about 130 characters – longer messages are only announced, not read).
  `MAX_REPLY_CHARS` and `MAX_PARTS` in `wrangler.toml` let you test how much the glasses really read:
  raise the length of one message, or send a longer answer as several messages in a row.
- The voice is Meta's, the wake word is always "Hey Meta".
- Questions and photos pass through WhatsApp/Meta, this Worker and the Claude API.
- Only the number in `ALLOWED_NUMBER` is answered.
- A photo and its question are separate messages unless the photo has a caption; a photo alone is described.

## Setup

1. **WhatsApp on the glasses** – install WhatsApp, connect it in the Meta AI app (Calling & messaging).
2. **Meta developer app** – developers.facebook.com → create an app with the WhatsApp product. On *API Setup*
   note the test number, its **Phone number ID** and the Graph version in the sample request, add your own
   WhatsApp number as a recipient and confirm the code. Create an access token (the first one lasts 24 hours;
   exchange it for a long-lived one). The **App secret** is under *App settings → Basic*.
3. **Deploy** – with a Cloudflare account:
   ```
   cd whatsapp-bridge
   # fill PHONE_NUMBER_ID, ALLOWED_NUMBER and GRAPH_VERSION in wrangler.toml
   npx wrangler deploy
   npx wrangler secret put ANTHROPIC_API_KEY
   npx wrangler secret put WHATSAPP_TOKEN
   npx wrangler secret put WHATSAPP_APP_SECRET
   npx wrangler secret put VERIFY_TOKEN      # any long random text you make up
   ```
4. **Webhook** – in the Meta app under *WhatsApp → Configuration*: callback URL = the Worker's address,
   verify token = the `VERIFY_TOKEN` you made up, then subscribe to the **messages** field.
5. **Contact** – save the test number in the iPhone's contacts under a name that is easy to say (e.g. "Claude"),
   and send it one message from WhatsApp by hand: the answer should come back within a few seconds.
6. **Glasses** – "Hey Meta, send a message to Claude on WhatsApp …".

`npx wrangler tail` shows what the Worker does (status codes only, never message text).
