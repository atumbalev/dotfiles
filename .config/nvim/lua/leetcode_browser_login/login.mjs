// Signs in to leetcode on a dedicated browser profile and prints
// "LEETCODE_SESSION=...; csrftoken=..." to stdout.
//
// usage: node login.mjs --browser <path> --profile <dir> --domain com|cn [--silent] [--timeout <sec>]
//
// The login window is a plain browser — no DevTools/debugging attached — so Cloudflare's
// "are you human" check treats it like any normal browser. The session is read straight
// from the profile's cookie database, which the browser flushes to disk every ~30s, so
// sign-in is noticed up to half a minute after you log in. The window is then closed.
//
// --silent only reads the session already stored in the profile (exit 2 if none).

import { spawn } from "node:child_process";
import { createDecipheriv, pbkdf2Sync } from "node:crypto";
import { readlinkSync } from "node:fs";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { parseArgs } from "node:util";

const { values: args } = parseArgs({
  options: {
    browser: { type: "string" },
    profile: { type: "string" },
    domain: { type: "string", default: "com" },
    silent: { type: "boolean", default: false },
    timeout: { type: "string", default: "600" },
  },
});

const host = `leetcode.${args.domain}`;
const deadline = Date.now() + Number(args.timeout) * 1000;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// --use-mock-keychain makes Chromium encrypt cookies with a fixed password instead of
// one from the macOS keychain, so they can be decrypted here without keychain prompts
const key = pbkdf2Sync("mock_password", "saltysalt", 1003, 16, "sha1");

function decrypt(enc, hasDomainHash) {
  const d = createDecipheriv("aes-128-cbc", key, Buffer.alloc(16, " "));
  const out = Buffer.concat([d.update(enc.subarray(3)), d.final()]); // strip "v10"
  // since db version 24 the plaintext starts with a sha256 of the cookie's domain
  return out.subarray(hasDomainHash ? 32 : 0).toString();
}

// LEETCODE_SESSION exists before login finishes (e.g. it holds only `socialaccount_state`
// while a Google/GitHub sign-in is in progress); it names a user only once you're in.
function isSignedIn(session) {
  try {
    return Boolean(JSON.parse(Buffer.from(session.split(".")[1], "base64url"))._auth_user_id);
  } catch {
    return false;
  }
}

/** @returns {string|null} the cookie string, if the profile holds a signed-in session */
function readSession() {
  let db;
  try {
    // immutable: read without locking, so this works while the browser has it open
    db = new DatabaseSync(`file:${join(args.profile, "Default", "Cookies")}?immutable=1`, { readOnly: true });
    const version = Number(db.prepare("select value from meta where key = 'version'").get()?.value);
    const jar = {};
    for (const row of db.prepare("select host_key, name, encrypted_value from cookies").all()) {
      if (row.host_key.replace(/^\./, "").endsWith(host)) {
        jar[row.name] = decrypt(Buffer.from(row.encrypted_value), version >= 24);
      }
    }
    if (jar.LEETCODE_SESSION && jar.csrftoken && isSignedIn(jar.LEETCODE_SESSION)) {
      return `LEETCODE_SESSION=${jar.LEETCODE_SESSION}; csrftoken=${jar.csrftoken}`;
    }
  } catch {
    // no profile yet, or caught the database mid-write — treat as not signed in
  } finally {
    db?.close();
  }
  return null;
}

// pid of a browser already running on this profile (its SingletonLock points at "<host>-<pid>")
function runningPid() {
  try {
    const pid = Number(readlinkSync(join(args.profile, "SingletonLock")).split("-").pop());
    process.kill(pid, 0);
    return pid;
  } catch {
    return null;
  }
}

function done(cookie) {
  process.stdout.write(cookie);
  process.exit(0);
}

let cookie = readSession();
if (cookie) done(cookie);
if (args.silent) {
  process.stderr.write("no stored session\n");
  process.exit(2);
}

// reuse a login window that's still open from an earlier attempt
let pid = runningPid();
if (!pid) {
  const win = spawn(
    args.browser,
    [
      `--user-data-dir=${args.profile}`,
      "--use-mock-keychain",
      "--no-first-run",
      "--no-default-browser-check",
      `https://${host}/accounts/login/`,
    ],
    { stdio: "ignore", detached: true },
  );
  win.on("error", (e) => {
    process.stderr.write(`failed to launch browser: ${e.message}\n`);
    process.exit(1);
  });
  pid = win.pid;
}

const alive = () => {
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
};

while (Date.now() < deadline) {
  await sleep(2000);
  cookie = readSession();
  if (cookie) {
    process.kill(pid, "SIGTERM"); // a normal quit — the session stays saved in the profile
    done(cookie);
  }
  if (!alive()) {
    // quitting flushes cookies, so this read is final
    cookie = readSession();
    if (cookie) done(cookie);
    process.stderr.write("browser was quit before sign-in finished\n");
    process.exit(2);
  }
}

process.stderr.write("timed out waiting for sign-in\n");
process.exit(1);
