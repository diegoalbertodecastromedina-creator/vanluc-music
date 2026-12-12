# VANLUC MUSIC

**Tu mundo. Tu música. Tu comunidad.**

VANLUC MUSIC es una plataforma musical en desarrollo para conectar oyentes y artistas independientes mediante descubrimiento, reproducción y experiencias comunitarias.

## Estado del proyecto

- Aplicación web principal: en desarrollo.
- Experiencia instalable PWA: manifiesto y service worker presentes.
- Aplicación Android APK: empaquetado, firma y pruebas pendientes.
- Página pública de descarga: se construirá después de verificar el APK.
- Desarrollo: priorizar herramientas gratuitas y evitar costos innecesarios.

## Funciones en desarrollo

### Oyentes
- Registro e inicio de sesión.
- Exploración y búsqueda musical.
- Reproducción y controles del reproductor.
- Biblioteca personal, favoritos y listas.
- Historial y continuidad de la experiencia.

### Artistas
- Perfiles de artistas independientes.
- Publicación de música autorizada.
- Catálogo y álbumes.
- Herramientas de gestión.

### Comunidad
- Conversaciones y contactos.
- Salas para compartir experiencias musicales.
- Funciones de comunicación y colaboración.

## Identidad visual vigente

- Negro profundo mate: base de la interfaz.
- Amarillo eléctrico: acentos y acciones principales.
- Azul eléctrico: energía, interacción y efectos de contacto.
- Evitar cobre, gris metálico y amarillo verdoso.

## Tecnología y distribución

La aplicación principal está implementada actualmente como una aplicación web en `index.html`, con integración de Supabase y servicios web. El manifiesto PWA y el service worker permiten preparar la experiencia instalable desde navegadores compatibles.

La ruta prevista para Android es empaquetar la aplicación con una solución como Capacitor, generar un APK firmado y comprobarlo en dispositivos reales antes de habilitar su descarga pública.

## Derechos musicales y privacidad

VANLUC mantendrá separadas las bibliotecas personales privadas y el catálogo público autorizado. La música subida por un usuario no se publicará automáticamente. La distribución de música de terceros requiere los permisos y licencias correspondientes.

## Calidad

El repositorio incorpora una validación automatizada para revisar:
- Sintaxis de JavaScript de la aplicación y los service workers.
- Validez del manifiesto PWA.
- Ausencia de identificadores HTML duplicados.

Estas comprobaciones estáticas no sustituyen las pruebas funcionales en navegadores y dispositivos Android.

**VANLUC MUSIC — 2026**
