import { readFile, writeFile } from "node:fs/promises";
import { resolve } from "node:path";

const manifestPath = resolve("android/app/src/main/AndroidManifest.xml");
let xml = await readFile(manifestPath, "utf8");

const permissions = [
  "android.permission.INTERNET",
  "android.permission.CAMERA",
  "android.permission.RECORD_AUDIO",
  "android.permission.MODIFY_AUDIO_SETTINGS",
  "android.permission.VIBRATE",
  "android.permission.POST_NOTIFICATIONS"
];

const missing = permissions.filter(permission => !xml.includes(`android:name="${permission}"`));
if (missing.length) {
  const declarations = missing.map(permission => `    <uses-permission android:name="${permission}" />`).join("\n");
  xml = xml.replace(/(<manifest\\b[^>]*>)/, `$1\n${declarations}`);
  await writeFile(manifestPath, xml, "utf8");
}
console.log("Permisos Android configurados:", permissions.join(", "));
