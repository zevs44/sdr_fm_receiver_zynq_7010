#!/usr/bin/env node
/**
 * component_release.mjs — карточка Компонента для конвейера 081 component uboot.
 *
 * Вход:  release_notes.md — карточка по шаблону templates/component_release.md
 *        (RT-027): заголовок с видом и датой сборки, поля «Тег», «Источник»,
 *        «База», «Версия», «Размер», «Дата публикации».
 * Выход: тот же блок с подставленными значениями сборки (файл или stdout).
 *
 *   node scripts/component_release.mjs <корень> <файл-назначения>
 *
 * Значения сборки передаются переменными окружения: COMPONENT_VARIANT,
 * RELEASE_TAG, SOURCE, COMMIT, BASE, SHA256, SIZE, DATE.
 * Сообщения об ошибках — на английском (WC-006), документ — на языке проекта.
 */

import fs from "node:fs";
import path from "node:path";

function fail(message) {
  console.error(`ERROR: ${message}`);
  process.exit(2);
}

const [rootArg, outArg] = process.argv.slice(2);
if (!rootArg) {
  fail("usage: node scripts/component_release.mjs <root> <output>");
}
const root = path.resolve(rootArg);
const source = path.join(root, "release_notes.md");
if (!fs.existsSync(source)) fail(`file not found: ${source}`);

const env = process.env;
const values = {
  variant: env.COMPONENT_VARIANT || "",
  tag: env.RELEASE_TAG || "",
  source: env.SOURCE || "",
  commit: env.COMMIT || "",
  base: env.BASE || "",
  sum: env.SHA256 || "",
  size: env.SIZE || "",
  date: env.DATE || "",
};
for (const [name, value] of Object.entries(values)) {
  if (!value) fail(`required environment variable is empty: ${name}`);
}

const HEADING = /^##\s+uboot\s+\S+,\s*\d{2}\.\d{2}\.\d{4}\s+\(([^)]+)\)\s*$/;
const line = (label, value) => `- ${label}: ${value}`;

let blocks = 0;
const lines = fs.readFileSync(source, "utf8").split(/\r?\n/);
const out = lines.map((text) => {
  const heading = text.match(HEADING);
  if (heading) {
    blocks += 1;
    return `## uboot ${values.variant}, ${values.date} (${heading[1]})`;
  }
  if (/^-\s*(Тег|Tag)\s*:/i.test(text)) return line(text.match(/^-\s*(Тег|Tag)/i)[1], `\`${values.tag}\``);
  if (/^-\s*(Источник|Source)\s*:/i.test(text)) {
    const label = text.match(/^-\s*(Источник|Source)/i)[1];
    return line(label, `\`${values.source}\`, commit \`${values.commit}\``);
  }
  if (/^-\s*(База|Base)\s*:/i.test(text)) return line(text.match(/^-\s*(База|Base)/i)[1], values.base);
  if (/^-\s*(Версия|Version)\s*:/i.test(text)) {
    return line(text.match(/^-\s*(Версия|Version)/i)[1], `\`sha256:${values.sum}\``);
  }
  if (/^-\s*(Размер|Size)\s*:/i.test(text)) {
    const label = text.match(/^-\s*(Размер|Size)/i)[1];
    const unit = /Size/i.test(label) ? "bytes" : "байт";
    return line(label, `\`${values.size}\` ${unit}`);
  }
  if (/^-\s*(Дата публикации|Published)\s*:/i.test(text)) {
    return line(text.match(/^-\s*(Дата публикации|Published)/i)[1], `\`${values.date}\``);
  }
  return text;
});

if (blocks === 0) fail(`no component card headings in ${source}`);
const result = `${out.join("\n").trimEnd()}\n`;
if (outArg) {
  fs.writeFileSync(path.resolve(outArg), result, "utf8");
} else {
  process.stdout.write(result);
}
