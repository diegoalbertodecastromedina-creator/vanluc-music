-- VANLUC MUSIC: metadatos de artista para canciones completas.
-- No modifica ni elimina filas y no cambia las políticas RLS existentes.
ALTER TABLE public.vanluc_tracks
  ADD COLUMN IF NOT EXISTS artist_name text,
  ADD COLUMN IF NOT EXISTS album_name text,
  ADD COLUMN IF NOT EXISTS artist_image_url text;

COMMENT ON COLUMN public.vanluc_tracks.artist_name IS 'Nombre del artista asociado a la pista.';
COMMENT ON COLUMN public.vanluc_tracks.album_name IS 'Álbum al que pertenece la pista.';
COMMENT ON COLUMN public.vanluc_tracks.artist_image_url IS 'URL directa de la imagen del artista para la pantalla de reproducción.';
