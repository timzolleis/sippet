/// <reference types="node" />
// A signed-in cook against `pnpm dev`, for local checks of the library: invitation → software passkey → DCR → consent → access token.
// Same flow as verify-local.ts, without the assertions. Local only: it writes into the local D1 file.
import { createHash, generateKeyPairSync, randomBytes, randomUUID } from "node:crypto"
import { readdirSync, statSync } from "node:fs"
import { DatabaseSync } from "node:sqlite"
import { Schema } from "effect"
import { cbor, json } from "./support.ts"

const sha256 = (data: Buffer | string) => createHash("sha256").update(data).digest()
const b64url = (data: Buffer) => data.toString("base64url")

const Challenge = Schema.Struct({ challenge: Schema.String })
const Registered = Schema.Struct({ user: Schema.Struct({ id: Schema.String }) })
const Client = Schema.Struct({ client_id: Schema.String })
const Redirect = Schema.Struct({ url: Schema.optional(Schema.String) })
const Consent = Schema.Struct({ url: Schema.String })
const Token = Schema.Struct({ access_token: Schema.String, refresh_token: Schema.optional(Schema.String) })

export type LocalCook = {
  cookId: string
  clientId: string
  token: string
  connect: (name: string) => Promise<{ clientId: string; token: string }>
  // The app's own client (sippet-app), as the device signs in: an access and a refresh token.
  connectDevice: () => Promise<{ token: string; refreshToken: string }>
  // A request with the cook's account session (the cookie jar of the passkey sign-in).
  request: (path: string, init?: RequestInit & { json?: Schema.Json }) => Promise<Response>
}

// The D1 file `pnpm dev` writes to: an old stage's file can lie next to it, so the one written last (its WAL counts).
export const localD1File = (): string => {
  const dir = ".alchemy/local/d1/cloudflare-runtime-D1DatabaseObject"
  const written = (path: string) => Math.max(...[path, `${path}-wal`].map((file) => statSync(file, { throwIfNoEntry: false })?.mtimeMs ?? 0))
  const files = readdirSync(dir).filter((name) => name.endsWith(".sqlite") && name !== "metadata.sqlite").map((name) => `${dir}/${name}`)
  const newest = files.sort((a, b) => written(b) - written(a))[0]

  if (newest === undefined) throw new Error(`no local D1 file in ${dir}; is pnpm dev running?`)

  return newest
}

export const signInLocalCook = async (origin = "http://localhost:1337"): Promise<LocalCook> => {
  const rpId = new URL(origin).hostname
  const jar = new Map<string, string>()

  const request = async (path: string, init: RequestInit & { json?: Schema.Json } = {}): Promise<Response> => {
    const headers = new Headers(init.headers)

    if (!headers.has("origin")) headers.set("origin", origin) // a check may send another

    if (jar.size > 0) headers.set("cookie", [...jar].map(([key, value]) => `${key}=${value}`).join("; "))

    if (init.json !== undefined) headers.set("content-type", "application/json")
    const response = await fetch(`${origin}${path}`, { ...init, headers, redirect: "manual", body: init.json === undefined ? init.body ?? null : JSON.stringify(init.json) })

    for (const cookie of response.headers.getSetCookie()) {
      const [pair] = cookie.split(";")
      const [key, ...rest] = pair!.split("=")
      const value = rest.join("=")

      if (value === "" || /max-age=0/i.test(cookie)) jar.delete(key!)
      else jar.set(key!, value)
    }

    return response
  }

  const invitation = randomBytes(32).toString("base64url")
  const db = new DatabaseSync(localD1File())
  const now = Date.now()
  db.prepare(`INSERT INTO invitation (id, token_hash, name, email, created_at, expires_at) VALUES (?, ?, ?, ?, ?, ?)`).run(
    randomUUID(), sha256(invitation).toString("hex"), "Local", `local-${randomUUID().slice(0, 8)}@example.com`, now, now + 14 * 24 * 3600 * 1000)
  db.close()

  const keys = generateKeyPairSync("ec", { namedCurve: "P-256" })
  const credentialId = randomBytes(16)
  const jwk = keys.publicKey.export({ format: "jwk" })
  const coseKey = cbor({ 1: 2, 3: -7, "-1": 1, "-2": Buffer.from(jwk.x!, "base64url"), "-3": Buffer.from(jwk.y!, "base64url") })
  const options = await json(Challenge, await request(`/api/auth/passkey/generate-register-options?context=${invitation}`))
  const clientDataJSON = Buffer.from(JSON.stringify({ type: "webauthn.create", challenge: options.challenge, origin, crossOrigin: false }))
  const authData = Buffer.concat([sha256(rpId), Buffer.from([0x45]), Buffer.alloc(4), Buffer.alloc(16), Buffer.from([0, credentialId.length]), credentialId, coseKey])

  const registered = await request(`/api/auth/passkey/verify-registration`, {
    method: "POST",
    json: {
      createSession: true,
      response: {
        id: b64url(credentialId), rawId: b64url(credentialId), type: "public-key",
        response: { clientDataJSON: b64url(clientDataJSON), attestationObject: b64url(cbor({ fmt: "none", attStmt: {}, authData })), transports: ["internal"] },
        clientExtensionResults: {},
      },
    },
  })

  if (registered.status !== 200) throw new Error(`registration failed: ${registered.status}`)
  const cookId = (await json(Registered, registered)).user.id

  // authorize → consent → token, for any client of the cook's (verify-local.ts has the same flow, with assertions)
  const authorize = async ({ clientId, redirectUri }: { clientId: string; redirectUri: string }) => {
    const verifier = b64url(randomBytes(32))
    const query = new URLSearchParams({ response_type: "code", client_id: clientId, redirect_uri: redirectUri, scope: "offline_access", state: "s1", code_challenge: b64url(sha256(verifier)), code_challenge_method: "S256", resource: `${origin}/mcp` })
    const authorized = await request(`/api/auth/oauth2/authorize?${query}`)
    const location = authorized.headers.get("location") ?? (await json(Redirect, authorized)).url

    if (location === undefined) throw new Error(`authorize answered ${authorized.status} without a redirect`)
    const next = new URL(location, origin)
    const consent = await json(Consent, await request(`/api/auth/oauth2/consent`, { method: "POST", json: { accept: true, oauth_query: next.search.slice(1) } }))
    const code = new URL(consent.url).searchParams.get("code")!

    return json(Token, await request(`/api/auth/oauth2/token`, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "authorization_code", code, redirect_uri: redirectUri, client_id: clientId, code_verifier: verifier, resource: `${origin}/mcp` }),
    }))
  }

  const connect = async (name: string) => {
    const redirectUri = "https://claude.ai/api/mcp/auth_callback"

    const client = await json(Client, await request(`/api/auth/oauth2/register`, {
      method: "POST",
      json: { client_name: name, redirect_uris: [redirectUri], token_endpoint_auth_method: "none", grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] },
    }))

    const token = await authorize({ clientId: client.client_id, redirectUri })

    return { clientId: client.client_id, token: token.access_token }
  }

  const connectDevice = async () => {
    const token = await authorize({ clientId: "sippet-app", redirectUri: "de.bastelboxx.sippet:/oauth" })

    if (token.refresh_token === undefined) throw new Error("the device got no refresh token")

    return { token: token.access_token, refreshToken: token.refresh_token }
  }

  const first = await connect("Claude (local)")

  return { cookId, clientId: first.clientId, token: first.token, connect, connectDevice, request }
}
