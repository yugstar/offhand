#!/bin/bash
# Run once, by the owner, on his own Mac: makes the certificate that every release is signed with and gives it to GitHub as two secrets.
# It is free and self-made. It lets macOS see that an update is the same app; it does not remove the "Not Opened" warning.
set -euo pipefail
repo=yugstar/offhand
folder="$HOME/Offhand certificate"
[ ! -e "$folder" ] || { echo "There is already one in $folder. A new one would make every user allow the app again."; exit 1; }
command -v gh >/dev/null || { echo "Install GitHub's tool first: brew install gh"; exit 1; }
gh secret list --repo $repo >/dev/null || { echo "Sign in first: gh auth login"; exit 1; }
umask 077
mkdir "$folder"; cd "$folder"
password=$(/usr/bin/openssl rand -hex 24)
/usr/bin/openssl req -x509 -newkey rsa:2048 -sha256 -days 7300 -nodes -keyout key.pem -out certificate.pem -subj "/CN=Offhand" \
    -addext "basicConstraints=critical,CA:false" -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey key.pem -in certificate.pem -name Offhand -out Offhand.p12 -passout "pass:$password"
rm key.pem
echo "$password" > password.txt
base64 -i Offhand.p12 | gh secret set CERTIFICATE --repo $repo
gh secret set CERTIFICATE_PASSWORD --repo $repo < password.txt
echo "Done. Keep the folder \"$folder\" safe and never share it: without it, a lost secret means that every user must allow the app again."
