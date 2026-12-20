#!/usr/bin/env node
/**
 * fetch_linters.js — локальные анализаторы одной командой (WC-011).
 *
 *   node scripts/fetch_linters.js --plan    показать URL и каталог, ничего не скачивать
 *   node scripts/fetch_linters.js           скачать, проверить SHA256 и распаковать
 *
 * Версии и контрольные суммы — `templates/linters.json`. Каталог — `.claude/tools`,
 * вне `tmp/`, чтобы очистка временных файлов (PR-017) анализаторы не удаляла
 * (`LINTERS_DIR` переопределяет). Без контрольной суммы загрузка помечается
 * предупреждением: upstream её не публикует.
 */
"use strict";

const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const ROOT = path.resolve(__dirname, "..");
const CONFIG = process.env.LINTERS_CONFIG || path.join(ROOT, "templates", "linters.json");
const DIR = path.resolve(process.env.LINTERS_DIR || path.join(process.cwd(), ".claude", "tools"));

function platformKey() {
  const os = process.platform === "win32" ? "windows" : process.platform;
  const arch = process.arch === "x64" ? "amd64" : process.arch;
  return `${os}_${arch}`;
}

function plan() {
  const data = JSON.parse(fs.readFileSync(CONFIG, "utf8"));
  const key = platformKey();
  for (const [name, spec] of Object.entries(data)) {
    const asset = spec.assets[key];
    if (!asset) {
      console.log(`${name}: нет ассета для ${key}`);
      continue;
    }
    const url = spec.url.replace("{version}", spec.version).replace("{file}", asset.file);
    console.log(`${name}: ${url} -> ${path.join(DIR, name)}`);
  }
}

function download(url, dest) {
  const r = spawnSync(
    "curl",
    ["-fsSL", "--retry", "5", "--retry-delay", "2", "--max-time", "120", "-o", dest, url],
    { encoding: "utf8" }
  );
  if (r.error || r.status !== 0) {
    throw new Error(`не скачано: ${url} (${String(r.stderr || r.error).trim()})`);
  }
}

/** Версия установленного анализатора: вывод `<бинарник> --version` (пусто — не установлен). */
function installedVersion(target) {
  if (!fs.existsSync(target)) return "";
  const win = process.platform === "win32";
  const r = spawnSync(win ? `"${target}"` : target, ["--version"], {
    encoding: "utf8",
    shell: win,
    timeout: 10000,
  });
  if (r.error || r.status !== 0) return "";
  return `${r.stdout || ""}\n${r.stderr || ""}`;
}

/** Версия из `templates/linters.json` встречается в выводе `--version` как отдельное число. */
function hasVersion(output, version) {
  const escaped = String(version).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(^|[^0-9.])${escaped}([^0-9.]|$)`).test(output);
}

function sha256(file) {
  return crypto.createHash("sha256").update(fs.readFileSync(file)).digest("hex");
}

function extract(archive, dir) {
  fs.mkdirSync(dir, { recursive: true });
  const name = archive.toLowerCase();
  const args = name.endsWith(".zip")
    ? ["-o", archive, "-d", dir]
    : name.endsWith(".tar.xz")
      ? ["-xJf", archive, "-C", dir]
      : ["-xzf", archive, "-C", dir];
  const bin = name.endsWith(".zip") ? "unzip" : "tar";
  const r = spawnSync(bin, args, { encoding: "utf8" });
  if (r.error || r.status !== 0) throw new Error(`не распаковано: ${archive}`);
}

function findBinary(dir, name) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      const found = findBinary(full, name);
      if (found) return found;
    } else if (entry.name === name || entry.name === name + ".exe") {
      return full;
    }
  }
  return null;
}

function apply() {
  const data = JSON.parse(fs.readFileSync(CONFIG, "utf8"));
  const key = platformKey();
  fs.mkdirSync(DIR, { recursive: true });
  for (const [name, spec] of Object.entries(data)) {
    const asset = spec.assets[key];
    if (!asset) {
      console.log(`${name}: пропущено, нет ассета для ${key}`);
      continue;
    }
    const url = spec.url.replace("{version}", spec.version).replace("{file}", asset.file);
    const target = path.join(DIR, name + (process.platform === "win32" ? ".exe" : ""));
    // #450: установленный анализатор нужной версии не перекачивается.
    if (hasVersion(installedVersion(target), spec.version)) {
      console.log(`${name}: ${target} (${spec.version}) — уже установлен`);
      continue;
    }
    const archive = path.join(DIR, asset.file);
    download(url, archive);
    if (asset.sha256) {
      const actual = sha256(archive);
      if (actual !== asset.sha256) {
        throw new Error(`${name}: SHA256 не совпал: ${actual}`);
      }
    } else {
      console.log(`${name}: SHA256 не задан — сверьте с официальным релизом`);
    }
    const out = path.join(DIR, name + "-unpack");
    extract(archive, out);
    const binary = findBinary(out, name);
    if (!binary) throw new Error(`${name}: бинарник не найден в архиве`);
    fs.copyFileSync(binary, target);
    fs.chmodSync(target, 0o755);
    fs.rmSync(archive, { force: true });
    fs.rmSync(out, { recursive: true, force: true });
    console.log(`${name}: ${target}`);
  }
}

try {
  if (process.argv.includes("--plan")) plan();
  else apply();
} catch (err) {
  console.error(`fetch_linters: ${err.message}`);
  process.exit(1);
}
