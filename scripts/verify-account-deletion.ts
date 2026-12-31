/// <reference types="node" />
// Deleting an account end to end against `pnpm dev` (account rule 9, hosting.md Deleting an account): a cook with a library,
// a device and Claude; then POST /api/account/delete, and nothing of the cook is left in D1, in the cook's object, or usable.
// Run: node scripts/verify-account-deletion.ts [http://localhost:1337]
import { copyFileSync, existsSync, readdirSync, rmSync, statSync } from "node:fs"
import { tmpdir } from "node:os"
import { DatabaseSync } from "node:sqlite"
import { localD1File, signInLocalCook } from "./local-cook.ts"
import { connectMcp, type Json } from "./support.ts"

const origin = process.argv[2] ?? "http://localhost:1337"

const step = (text: string) => console.log(`\n── ${text}`)

const check = (label: string, ok: boolean, detail?: Json) => {
  console.log(`   ${ok ? "ok  " : "FAIL"} ${label}${ok || detail === undefined ? "" : `  ${JSON.stringify(detail)}`}`)

  if (!ok) process.exitCode = 1
}

const deviceHeaders = (token: string) => ({
  authorization: `Bearer ${token}`,
  "x-device-id": "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed",
  "x-device-name": "verify-account-deletion",
  "content-type": "application/json",
})

const device = (token: string, path: string, body?: Json) =>
  fetch(`${origin}${path}`, { method: body === undefined ? "GET" : "POST", headers: deviceHeaders(token), body: body === undefined ? null : JSON.stringify(body) })

// Rows naming the cook, per table. Read-only, so the running Worker keeps the file.
const rowsOf = (cookId: string) => {
  const db = new DatabaseSync(localD1File(), { readOnly: true })
  const count = (sql: string) => Number(db.prepare(sql).get(cookId)?.["n"])

  const rows = {
    user: count(`SELECT count(*) n FROM "user" WHERE id = ?`),
    session: count(`SELECT count(*) n FROM session WHERE userId = ?`),
    passkey: count(`SELECT count(*) n FROM passkey WHERE userId = ?`),
    invitation: count(`SELECT count(*) n FROM invitation WHERE user_id = ?`),
    oauthConsent: count(`SELECT count(*) n FROM oauthConsent WHERE userId = ?`),
    oauthRefreshToken: count(`SELECT count(*) n FROM oauthRefreshToken WHERE userId = ?`),
    oauthAccessToken: count(`SELECT count(*) n FROM oauthAccessToken WHERE userId = ?`),
  }

  db.close()

  return rows
}

step("a cook with a library, a device, and Claude")

const cook = await signInLocalCook(origin)
const phone = await cook.connectDevice()
const claude = await connectMcp({ origin, token: cook.token })

check("Claude adds a recipe", !(await claude.call("add_recipe", {
  title: "Pfannkuchen",
  yield: { amount: { value: 4, unit: "serving" } },
  edits: [{ op: "add_ingredient", key: "mehl", item: "Mehl" }, { op: "add_step", key: "braten", label: "ausbacken", uses: ["mehl"] }],
})).isError)

check("the device files it", (await device(phone.token, "/api/device/library/edits", { edits: [{ op: "create_collection", name: "Frühstück", recipeIds: [] }] })).status === 200)

const { oauthAccessToken: _jwts, ...stored } = rowsOf(cook.cookId) // access tokens are JWTs: no rows to begin with

check("D1 has the cook's user, session, passkey, invitation, consents and refresh tokens", Object.values(stored).every((n) => n > 0), stored)

// The device listens live, as the app does while open; the deletion must close it with 4410, not 4401.
const socket = await new Promise<WebSocket>((resolve, reject) => {
  // SAFETY: Node's WebSocket (undici) takes {headers} as its second argument; the DOM typings don't know it.
  const opening = new WebSocket(`${origin.replace(/^http/, "ws")}/api/device/live`, { headers: deviceHeaders(phone.token) } as never)

  opening.addEventListener("open", () => resolve(opening))
  opening.addEventListener("error", () => reject(new Error("the live socket didn't open")))
})

const closed = new Promise<number>((resolve) => socket.addEventListener("close", (event) => resolve(event.code)))

step("refusals")

check("no session → 401", (await fetch(`${origin}/api/account/delete`, { method: "POST", headers: { origin } })).status === 401)

check("another origin → 403", (await cook.request(`/api/account/delete`, { method: "POST", headers: { origin: "https://evil.example" } })).status === 403)

check("GET → 405", (await cook.request(`/api/account/delete`)).status === 405)


// A session signed in 10 minutes ago, then signed in again (the page does that with a passkey).
const signedInAt = (when: string) => {
  const db = new DatabaseSync(localD1File())

  db.prepare(`UPDATE session SET createdAt = ? WHERE userId = ?`).run(when, cook.cookId)
  db.close()
}

signedInAt(new Date(Date.now() - 10 * 60_000).toISOString())

check("a sign-in older than 5 minutes → 401", (await cook.request(`/api/account/delete`, { method: "POST" })).status === 401)

signedInAt(new Date().toISOString())

check("nothing was deleted", rowsOf(cook.cookId).user === 1)

step("delete")

check("POST /api/account/delete → 204", (await cook.request(`/api/account/delete`, { method: "POST" })).status === 204)

const after = rowsOf(cook.cookId)

// Node's close event waits for the TCP close after the close frame, which local workerd takes 10–20 s to send.
const closeCode = await Promise.race([closed, new Promise<number>((resolve) => setTimeout(() => resolve(0), 30_000))])

check("the device's live socket is closed with 4410", closeCode === 4410, closeCode)

check("no row in D1 names the cook", Object.values(after).every((n) => n === 0), after)

// The cook's object: the file written last under the local CookLibrary folders. Copied, because workerd holds it.
const tablesOfNewestObject = () => {
  const files = readdirSync(".alchemy/local", { withFileTypes: true })
    .filter((entry) => entry.isDirectory() && entry.name.endsWith("-CookLibrary"))
    .flatMap((entry) => readdirSync(`.alchemy/local/${entry.name}`).filter((name) => name.endsWith(".sqlite") && name !== "metadata.sqlite").map((name) => `.alchemy/local/${entry.name}/${name}`))

  const newest = files.sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs)[0]!
  const copy = `${tmpdir()}/verify-account-deletion.sqlite`

  rmSync(`${copy}-wal`, { force: true })
  copyFileSync(newest, copy)

  if (existsSync(`${newest}-wal`)) copyFileSync(`${newest}-wal`, `${copy}-wal`)
  const db = new DatabaseSync(copy)
  const tables = db.prepare(`SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name`).all().map((row) => String(row["name"]))
  const kv = db.prepare(`SELECT key FROM _cf_KV`).all().map((row) => String(row["key"]))

  db.close()

  return { tables, kv }
}

const object = tablesOfNewestObject()

check("the cook's object holds only the tombstone", JSON.stringify(object) === JSON.stringify({ tables: ["_cf_KV", "_cf_METADATA"], kv: ["accountDeletedAt"] }), object)

step("nothing of the cook is usable")

check("the device's access token on the library → 410, so it forgets its copy", (await device(phone.token, "/api/device/library")).status === 410)

check("the device's refresh token → refused", !(await fetch(`${origin}/api/auth/oauth2/token`, {
  method: "POST",
  headers: { "content-type": "application/x-www-form-urlencoded" },
  body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: phone.refreshToken, client_id: "sippet-app", resource: `${origin}/mcp` }),
})).ok)

const again = await connectMcp({ origin, token: cook.token }).then(() => "connected", () => "refused")

check("Claude's access token on /mcp → refused", again === "refused")

check("the session is gone", (await (await cook.request(`/api/auth/get-session`)).text()) === "null")

check("deleting again → 401", (await cook.request(`/api/account/delete`, { method: "POST" })).status === 401)
