import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { resolve } from "node:path";

const root = process.cwd();
const webDir = resolve(root, "www");

await rm(webDir, { recursive: true, force: true });
await mkdir(resolve(webDir, "assets"), { recursive: true });

let html = await readFile(resolve(root, "index.html"), "utf8");

// El service worker de GitHub Pages usa el prefijo /vanluc-music/.
// Dentro de Capacitor la aplicación se sirve desde https://localhost/,
// por lo que se evita registrar esa ruta web incorrecta en Android.
const originalRegistration = 'if ("serviceWorker" in navigator) {';
const nativeSafeRegistration = 'if (!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()) && "serviceWorker" in navigator) {';
if (!html.includes(originalRegistration)) {
  throw new Error("No se encontró el bloque de registro del service worker esperado. No se modificó el HTML.");
}
html = html.replace(originalRegistration, nativeSafeRegistration);

await writeFile(resolve(webDir, "index.html"), html, "utf8");
await cp(resolve(root, "assets/vanluc-mark.svg"), resolve(webDir, "assets/vanluc-mark.svg"));
await cp(resolve(root, "manifest.webmanifest"), resolve(webDir, "manifest.webmanifest"));

console.log("VANLUC MUSIC: paquete web preparado en /www");
console.log("Service worker web desactivado únicamente dentro de Capacitor.");
