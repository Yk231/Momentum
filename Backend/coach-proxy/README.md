# VivaLift coach proxy

A Cloudflare Worker that sits between the app and the Anthropic API, so the API key never
ships in the app. It pins the model and `max_tokens`, checks an app token, and rate-limits per IP.

## Deploy (about 5 minutes)

1. Create a free Cloudflare account, and get an API key at console.anthropic.com.
   Set a monthly spend limit there while you're at it.
2. From this folder:

   ```sh
   npx wrangler login
   npx wrangler secret put ANTHROPIC_API_KEY   # paste your key
   npx wrangler secret put APP_TOKEN           # paste any long random string, e.g. from `openssl rand -hex 24`
   npx wrangler deploy
   ```

3. `deploy` prints a URL like `https://vivalift-coach.<you>.workers.dev`. In
   `VivaLift/Services/AI/CoachConfig.swift`, set:
   - `proxyURL` to that URL plus `/v1/coach`
   - `appToken` to the same string you gave `APP_TOKEN`

## Test it

```sh
curl -s https://vivalift-coach.<you>.workers.dev/v1/coach \
  -H "content-type: application/json" -H "X-VivaLift-Token: <your token>" \
  -d '{"system":"Be brief.","messages":[{"role":"user","content":"Say hi"}],"tools":[]}'
```

Watch live logs with `npx wrangler tail`.

## Notes

- The model is set in `src/index.js` (`MODEL`). Swap in a Haiku model to cut cost.
- The app token is not a real secret, because anything in an app binary can be extracted.
  The rate limit and the Anthropic spend limit are what actually protect your budget.
  Before a public App Store release, consider adding App Attest.
