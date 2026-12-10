const { sign } = require("node:crypto");

const APP_ID = "6845576716";
const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");

async function verifyApp() {
  const { KEY_ID, ISSUER_ID, KEY_P8, BUNDLE_ID } = process.env;
  if (!KEY_ID || !ISSUER_ID || !KEY_P8) {
    throw new Error("Set the three APP_STORE_CONNECT_* secrets in GitHub Actions.");
  }

  const now = Math.floor(Date.now() / 1000);
  const header = encode({ alg: "ES256", kid: KEY_ID, typ: "JWT" });
  const claims = encode({ iss: ISSUER_ID, iat: now, exp: now + 300, aud: "appstoreconnect-v1" });
  const token = `${header}.${claims}`;
  const signature = sign("sha256", Buffer.from(token), {
    key: KEY_P8,
    dsaEncoding: "ieee-p1363",
  }).toString("base64url");

  const url = new URL(`https://api.appstoreconnect.apple.com/v1/apps/${APP_ID}`);
  url.searchParams.set("fields[apps]", "name,bundleId");
  const response = await fetch(url, {
    headers: { Authorization: `Bearer ${token}.${signature}` },
    signal: AbortSignal.timeout(30_000),
  });
  if (!response.ok) {
    throw new Error(`App Store Connect returned HTTP ${response.status} for app ${APP_ID}.`);
  }

  const { data } = await response.json();
  if (data.id !== APP_ID || !BUNDLE_ID || data.attributes.bundleId !== BUNDLE_ID) {
    throw new Error(`Archive bundle ID ${BUNDLE_ID} does not match App Store Connect app ${APP_ID} (${data.attributes.bundleId}).`);
  }

  console.log(`Verified ${data.attributes.name} (${APP_ID}, ${BUNDLE_ID}).`);
}

verifyApp().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
