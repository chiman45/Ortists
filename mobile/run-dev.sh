#!/bin/zsh
# Runs the app against the website on this Mac (start it first: `npm run dev -- -H 0.0.0.0` in the repo root).
# Reads the public Clerk key from ../.env.local and uses this Mac's Wi-Fi address for the API.
cd "${0:A:h}"
KEY=$(grep '^NEXT_PUBLIC_CLERK_PUBLISHABLE_KEY=' ../.env.local | cut -d= -f2- | tr -d '"')
IP=$(ipconfig getifaddr en0)
[[ -z $KEY ]] && { echo "No NEXT_PUBLIC_CLERK_PUBLISHABLE_KEY in ../.env.local"; exit 1; }
[[ -z $IP ]] && { echo "Not on Wi-Fi (no address on en0)"; exit 1; }
echo "API: http://$IP:3000"
exec flutter run --dart-define=CLERK_PUBLISHABLE_KEY=$KEY --dart-define=API_BASE_URL=http://$IP:3000 "$@"
