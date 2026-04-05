const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const rootDir = path.resolve(__dirname, "..", "..");
const figuresDir = path.join(rootDir, "lunwen", "figures");
const outputDir = path.join(figuresDir, "export");
const cliPath = path.join(
  rootDir,
  "node_modules",
  ".bin",
  process.platform === "win32" ? "mmdc.cmd" : "mmdc"
);

function runMmdc(args) {
  if (process.platform === "win32") {
    execFileSync("C:\\Windows\\System32\\cmd.exe", ["/c", cliPath, ...args], {
      cwd: rootDir,
      stdio: "inherit"
    });
    return;
  }

  execFileSync(cliPath, args, {
    cwd: rootDir,
    stdio: "inherit"
  });
}

function ensureDirectory(directoryPath) {
  fs.mkdirSync(directoryPath, { recursive: true });
}

function getFigureFiles() {
  return fs
    .readdirSync(figuresDir)
    .filter((fileName) => fileName.endsWith(".mmd"))
    .sort((left, right) => left.localeCompare(right, "zh-CN"));
}

function exportFigure(sourceName) {
  const sourcePath = path.join(figuresDir, sourceName);
  const baseName = path.basename(sourceName, ".mmd");
  const pngPath = path.join(outputDir, `${baseName}.png`);
  const svgPath = path.join(outputDir, `${baseName}.svg`);

  const commonArgs = ["-i", sourcePath, "-b", "white", "-t", "default", "-w", "1600", "-s", "2"];

  runMmdc([...commonArgs, "-o", pngPath]);
  runMmdc([...commonArgs, "-o", svgPath]);

  return { pngPath, svgPath };
}

function main() {
  ensureDirectory(outputDir);

  const figures = getFigureFiles();
  if (!figures.length) {
    console.log("No Mermaid files found.");
    return;
  }

  console.log(`Exporting ${figures.length} Mermaid figure(s)...`);

  for (const figure of figures) {
    console.log(`\n[export] ${figure}`);
    const result = exportFigure(figure);
    console.log(`[done] ${path.relative(rootDir, result.pngPath)}`);
    console.log(`[done] ${path.relative(rootDir, result.svgPath)}`);
  }

  console.log("\nAll Mermaid figures exported successfully.");
}

main();
