import fs from "node:fs";
import { createRequire } from "node:module";
const E2E = process.env.HARBOR_E2E_DIR || "/workspace/harbor-messaging-e2e";
const { importJWK, SignJWT } = await import(createRequire(`${E2E}/harbor/package.json`).resolve("jose"));
const jwk = JSON.parse(fs.readFileSync(`${E2E}/oauth-signing.jwk`, "utf8"));
const key = await importJWK(jwk, "EdDSA");
const who = { buyer: "b3314df6-faee-5a64-a2ee-e21a78aa0fb7", seller: "dafb61e9-4562-527a-b506-f09653de2475" };
for (const [name, sub] of Object.entries(who)) {
  const t = await new SignJWT({ scope: "mcp mcp:read mcp:write harbor:read harbor:write" })
    .setProtectedHeader({ alg: "EdDSA", kid: jwk.kid, typ: "at+jwt" })
    .setIssuer("http://127.0.0.1:3032").setSubject(sub).setAudience("http://127.0.0.1:3032/mcp")
    .setIssuedAt().setExpirationTime("30d").sign(key);
  fs.writeFileSync(`${E2E}/keys/${name}.jwt`, t, { mode: 0o600 });
}
console.log("minted");
