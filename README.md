# DownieLite

MVP de una app macOS inspirada en el flujo de Downie, limitado a descargas de URLs directas de audio y video.

## Incluye

- Interfaz SwiftUI con pestanas de inicio, cola, historial y ajustes.
- Cola de descargas con `URLSessionDownloadTask`.
- Validacion remota con `HEAD` y fallback `Range` antes de descargar.
- Persistencia local en `Application Support`.
- Configuracion basica de carpeta destino, concurrencia y vigilancia del portapapeles.

## Limitaciones

- No resuelve paginas de plataformas como YouTube o Instagram.
- Solo acepta enlaces directos a archivos como `mp4`, `mov`, `mp3` o `webm`.
- La suite automatizada todavia no esta montada en este entorno porque SwiftPM aqui no expone `XCTest` ni `Testing`.

## Ejecutar

```bash
cd DownieLite
swift build
swift run
```
