# Ícono y miniaturas

1. Pon las capturas reales del juego (sin interfaz) en `marketing/capturas/` con estos nombres:
   `icono`, `islas`, `mascotas`, `huevo`, `arena`, `orbes` (.png o .jpg).
2. Ejecuta: `python tools/marketing/componer.py` (necesita `pip install pillow`).
3. Las imágenes listas quedan en `marketing/listas/`:
   - `icono.png` (512x512) → Creator Hub > tu experiencia > Lugares/Detalles > Ícono
   - `miniatura_*.png` (1920x1080) → Creator Hub > Miniaturas
