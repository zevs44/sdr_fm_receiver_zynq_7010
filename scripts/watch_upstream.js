#!/usr/bin/env node
/**
 * watch_upstream.js — сверка закреплённых версий проекта с исходным репозиторием
 * OpenWrt (RT-034, RT-035).
 *
 *   node scripts/watch_upstream.js [корень-проекта]
 *
 * Закреплённая версия читается из OPENWRT_VERSION_FILE, доступная — из тегов
 * OPENWRT_UPSTREAM_SLUG (git ls-remote: без лимита API и без токена).
 *
 * Файлы результата (в корне проекта, имена — из configs/project.env):
 *   WATCH_VERSIONS_FILE — вид|имя|текущая версия|последняя версия|источник
 *   WATCH_UPDATES_FILE  — вид|имя|версия|текущая версия|источник (при обновлении)
 *   WATCH_PATCHES_FILE  — ok|FAIL|имя-патча — проверка стека патчей на новом теге
 *
 * Отчёт печатается в stdout (его читает Summary прогона).
 * Код возврата: 0 — версии актуальны, 10 — найдено обновление (не ошибка),
 * 1 — ошибка проверки.
 *
 * Сетевые вызовы git повторяются до трёх раз при временном сбое (WF-026).
 * Сообщения консоли — на английском: журнал шага читают в конвейере.
 */

"use strict";

const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(process.argv[2] || ".");
const STABLE_TAG = /^v[0-9]+\.[0-9]+\.[0-9]+$/;
const RETRY_ATTEMPTS = 3;
const RETRY_PAUSE_MS = 2000;
const REQUIRED_ENV = [
  "OPENWRT_REPO_URL",
  "OPENWRT_UPSTREAM_SLUG",
  "OPENWRT_UPSTREAM_NAME",
  "OPENWRT_VERSION_FILE",
  "TARGET_PATCHES_DIR",
  "WATCH_VERSIONS_FILE",
  "WATCH_UPDATES_FILE",
  "WATCH_PATCHES_FILE",
];

/** Константы проекта: configs/project.env (BL-016), без повтора литералов в коде. */
function readProjectEnv() {
  const file = path.join(ROOT, "configs", "project.env");
  if (!fs.existsSync(file)) {
    throw new Error(`project constants file is missing: ${file}`);
  }
  const env = {};
  for (const line of fs.readFileSync(file, "utf8").split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith("#")) continue;
    const at = trimmed.indexOf("=");
    if (at <= 0) continue;
    const key = trimmed.slice(0, at).trim();
    let value = trimmed.slice(at + 1).trim();
    if (value.startsWith('"') && value.endsWith('"')) value = value.slice(1, -1);
    env[key] = value;
  }
  for (const key of REQUIRED_ENV) {
    if (!env[key]) throw new Error(`configs/project.env has no ${key}`);
  }
  return env;
}

const PROJECT = (() => {
  try {
    return readProjectEnv();
  } catch (err) {
    console.log(`ERROR: ${err.message}`);
    process.exit(1);
  }
})();
const OPENWRT_URL = PROJECT.OPENWRT_REPO_URL;
const OPENWRT_SLUG = PROJECT.OPENWRT_UPSTREAM_SLUG;
const OPENWRT_NAME = PROJECT.OPENWRT_UPSTREAM_NAME;
const VERSION_FILE = PROJECT.OPENWRT_VERSION_FILE;
const PATCHES_DIR = PROJECT.TARGET_PATCHES_DIR;
const VERSIONS_FILE = PROJECT.WATCH_VERSIONS_FILE;
const UPDATES_FILE = PROJECT.WATCH_UPDATES_FILE;
const PATCHES_FILE = PROJECT.WATCH_PATCHES_FILE;
const KIND = "upstream";

/** Сравнение стабильных тегов vX.Y.Z по числам (не по алфавиту). */
function compareVersions(a, b) {
  const pa = a.slice(1).split(".").map(Number);
  const pb = b.slice(1).split(".").map(Number);
  for (let i = 0; i < 3; i += 1) {
    if (pa[i] !== pb[i]) return pa[i] - pb[i];
  }
  return 0;
}

function run(cmd, args, options) {
  return execFileSync(cmd, args, {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    ...options,
  });
}

/** Сетевой вызов git с повтором до трёх раз (WF-026). */
function runNetwork(cmd, args, options) {
  let lastError;
  for (let attempt = 1; attempt <= RETRY_ATTEMPTS; attempt += 1) {
    try {
      return run(cmd, args, options);
    } catch (err) {
      lastError = err;
      if (attempt < RETRY_ATTEMPTS) {
        console.log(`retry ${attempt}/${RETRY_ATTEMPTS}: ${cmd} ${args.join(" ")}`);
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, RETRY_PAUSE_MS);
      }
    }
  }
  throw lastError;
}

/** Последний стабильный тег исходного репозитория. */
function latestStableTag() {
  const out = runNetwork("git", ["ls-remote", "--tags", "--refs", OPENWRT_URL]);
  const tags = out
    .split(/\r?\n/)
    .map((line) => line.split("\t")[1] || "")
    .map((ref) => ref.replace(/^refs\/tags\//, ""))
    .filter((tag) => STABLE_TAG.test(tag))
    .sort(compareVersions);
  return tags[tags.length - 1] || "";
}

/**
 * Проверка, что стек патчей PATCHES_DIR ложится на новый тег: патчи
 * накладываются по порядку имён на временный клон — как это делает apply.sh.
 * Индивидуальная проверка патча на чистом дереве неверна: часть патчей
 * зависит от предыдущих (0200 — от 0001, 0600 — от 0500).
 */
function checkPatchStack(tag, results) {
  const patchesDir = path.join(ROOT, PATCHES_DIR);
  if (!fs.existsSync(patchesDir)) return;
  const patches = fs
    .readdirSync(patchesDir)
    .filter((name) => name.endsWith(".patch"))
    .sort();
  if (patches.length === 0) return;
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "watch-upstream-"));
  try {
    runNetwork("git", ["clone", "--depth", "1", "--branch", tag, "--quiet", OPENWRT_URL, tmp]);
    for (const name of patches) {
      const file = path.join(patchesDir, name);
      try {
        run("git", ["-C", tmp, "apply", "--check", "-p1", file], { stdio: ["ignore", "pipe", "pipe"] });
        run("git", ["-C", tmp, "apply", "-p1", file], { stdio: ["ignore", "pipe", "pipe"] });
        results.push({ name, ok: true, detail: "" });
      } catch (err) {
        const detail = String((err.stderr || err.stdout || err.message || "").trim())
          .split(/\r?\n/)
          .slice(0, 3)
          .join("; ");
        results.push({ name, ok: false, detail });
      }
    }
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
}

function main() {
  const versionPath = path.join(ROOT, VERSION_FILE);
  if (!fs.existsSync(versionPath)) {
    console.log(`ERROR: ${VERSION_FILE} is missing in ${ROOT}`);
    return 1;
  }
  const current = fs.readFileSync(versionPath, "utf8").trim();
  if (!current) {
    console.log(`ERROR: ${VERSION_FILE} is empty`);
    return 1;
  }
  let latest;
  try {
    latest = latestStableTag();
  } catch (err) {
    console.log(`ERROR: cannot list upstream tags: ${err.message}`);
    return 1;
  }
  if (!latest) {
    console.log("ERROR: no stable OpenWrt tag found");
    return 1;
  }

  const source = OPENWRT_SLUG;
  fs.writeFileSync(path.join(ROOT, VERSIONS_FILE), `${KIND}|${OPENWRT_NAME}|${current}|${latest}|${source}\n`);
  console.log(`upstream ${OPENWRT_NAME}: pinned ${current}, latest ${latest} (${source})`);

  if (compareVersions(latest, current) <= 0) {
    console.log("upstream versions are current");
    return 0;
  }

  fs.writeFileSync(path.join(ROOT, UPDATES_FILE), `${KIND}|${OPENWRT_NAME}|${latest}|${current}|${source}\n`);
  console.log(`update found: ${OPENWRT_NAME} ${current} -> ${latest}`);

  const results = [];
  try {
    checkPatchStack(latest, results);
  } catch (err) {
    console.log(`ERROR: patch stack check failed: ${err.message}`);
    return 1;
  }
  for (const item of results) {
    const line = `${item.ok ? "ok" : "FAIL"}|${item.name}`;
    if (item.detail) console.log(`${line} (${item.detail})`);
    else console.log(line);
  }
  fs.writeFileSync(
    path.join(ROOT, PATCHES_FILE),
    results.map((item) => `${item.ok ? "ok" : "FAIL"}|${item.name}\n`).join("")
  );
  const failed = results.filter((item) => !item.ok);
  if (failed.length === 0) {
    console.log(`patch stack applies to ${latest}: ${results.length} patch(es)`);
  } else {
    console.log(`patch stack does NOT apply to ${latest}: ${failed.length} of ${results.length} patch(es) failed`);
  }
  return 10;
}

process.exitCode = main();
