-- Kyora · Clan · Pembaruan katalog Emblem & Warna Gacha Clan yang unik & beragam,
-- serta pembersihan item di luar emblem/warna. Aman dijalankan berulang.
SELECT pg_advisory_xact_lock(20270113);

-- Nonaktifkan item gacha yang bukan emblem atau warna (jika ada).
UPDATE public.clan_gacha_items
SET is_active = false
WHERE kind NOT IN ('emblem', 'warna');

-- Perbarui seluruh Emblem & Warna yang sebelumnya duplikat ikon/warna menjadi desain & palet unik.
INSERT INTO public.clan_gacha_items (id, kind, name, description, rarity, color_hex, symbol, icon, weight, is_active) VALUES
  -- Common (C)
  ('emblem_c_1', 'emblem', 'Perisai Ksatria',     'Lambang perisai pelindung barisan depan.',      'C', '#60A5FA', 'perisai', 'perisai', 1, true),
  ('emblem_c_2', 'emblem', 'Roh Embun',           'Roh penjaga lembut dari lembah pagi.',          'C', '#34D399', 'roh',     'roh',     1, true),
  ('emblem_c_3', 'emblem', 'Bintang Fajar',       'Bintang penunjuk arah pengembara.',             'C', '#94A3B8', 'bintang', 'bintang', 1, true),
  ('emblem_c_4', 'emblem', 'Sabit Senja',         'Lengkung bulan sabit malam tenang.',            'C', '#818CF8', 'bulan',   'bulan',   1, true),
  ('warna_c_1',  'warna',  'Biru Samudra',        'Pita warna biru samudra klasik.',               'C', '#2563EB', 'warna',   'warna',   1, true),
  ('warna_c_2',  'warna',  'Hijau Rimbun',        'Pita warna hijau daun zamrud.',                 'C', '#059669', 'warna',   'warna',   1, true),
  ('warna_c_3',  'warna',  'Baja Perak',          'Pita warna perak baja elegan.',                 'C', '#475569', 'warna',   'warna',   1, true),
  ('warna_c_4',  'warna',  'Indigo Malam',        'Pita warna indigo langit malam.',               'C', '#4F46E5', 'warna',   'warna',   1, true),

  -- Rare (R)
  ('emblem_r_1', 'emblem', 'Pedang Penjaga',      'Perisai suci berpadu bilah pedang cahaya.',     'R', '#38BDF8', 'pedang',  'pedang',  1, true),
  ('emblem_r_2', 'emblem', 'Api Bara',            'Kobaran semangat tempur yang tak padam.',       'R', '#FB7185', 'api',     'api',     1, true),
  ('emblem_r_3', 'emblem', 'Roh Tempest',         'Roh badai biru yang lincah dan tangguh.',       'R', '#2DD4BF', 'roh',     'roh',     1, true),
  ('emblem_r_4', 'emblem', 'Bulan Sabit Perak',   'Lambang sabit perak penguasa bayangan.',        'R', '#60A5FA', 'bulan',   'bulan',   1, true),
  ('warna_r_1',  'warna',  'Sian Langit',         'Pita warna biru langit cerah.',                 'R', '#0284C7', 'warna',   'warna',   1, true),
  ('warna_r_2',  'warna',  'Merah Bara',          'Pita warna merah membara.',                     'R', '#DC2626', 'warna',   'warna',   1, true),
  ('warna_r_3',  'warna',  'Toska Aurora',        'Pita warna toska cahaya utara.',                'R', '#0D9488', 'warna',   'warna',   1, true),
  ('warna_r_4',  'warna',  'Biru Kobalt',         'Pita warna biru kobalt tajam.',                 'R', '#1D4ED8', 'warna',   'warna',   1, true),

  -- Epic (E)
  ('emblem_e_1', 'emblem', 'Sayap Valkyrie',      'Sepasang sayap perak penembus cakrawala.',      'E', '#C084FC', 'sayap',   'sayap',   1, true),
  ('emblem_e_2', 'emblem', 'Salib Royal',         'Lambang kehormatan ordo kerajaan kuno.',        'E', '#F472B6', 'salib',   'salib',   1, true),
  ('emblem_e_3', 'emblem', 'Kristal Es',          'Inti kristal abadi dari puncak salju.',         'E', '#22D3EE', 'kristal', 'kristal', 1, true),
  ('emblem_e_4', 'emblem', 'Pedang Cahaya',       'Perisai dan pedang suci pembelah kegelapan.',   'E', '#A855F7', 'pedang',  'pedang',  1, true),
  ('warna_e_1',  'warna',  'Ungu Violet Kyora',   'Pita warna ungu violet khas Kyora.',            'E', '#7052E8', 'warna',   'warna',   1, true),
  ('warna_e_2',  'warna',  'Magenta Komet',       'Pita warna merah muda komet kosmik.',           'E', '#DB2777', 'warna',   'warna',   1, true),
  ('warna_e_3',  'warna',  'Sian Glasial',        'Pita warna es kristal bercahaya.',              'E', '#0891B2', 'warna',   'warna',   1, true),
  ('warna_e_4',  'warna',  'Amethyst Pekat',      'Pita warna batu kecubung kerajaan.',            'E', '#7E22CE', 'warna',   'warna',   1, true),

  -- Legendary (L)
  ('emblem_l_1', 'emblem', 'Naga Badai',          'Siluet naga kuno penguasa petir dan langit.',   'L', '#F59E0B', 'naga',    'naga',    1, true),
  ('emblem_l_2', 'emblem', 'Salib Mahkota',       'Lambang kekaisaran bermahkota emas murni.',     'L', '#FBBF24', 'salib',   'salib',   1, true),
  ('emblem_l_3', 'emblem', 'Phoenix Surya',       'Api suci burung phoenix yang bangkit abadi.',   'L', '#FB923C', 'api',     'api',     1, true),
  ('warna_l_1',  'warna',  'Emas Kaisar',         'Pita warna emas kemuliaan para raja.',          'L', '#D97706', 'warna',   'warna',   1, true),
  ('warna_l_2',  'warna',  'Cokelat Imperial',    'Pita warna perunggu-emas khas klan Imperial.',  'L', '#92400E', 'warna',   'warna',   1, true),
  ('warna_l_3',  'warna',  'Royal Sapphire',      'Pita warna safir kerajaan berkilau.',           'L', '#1E40AF', 'warna',   'warna',   1, true),

  -- Mythic (M)
  ('emblem_m_1', 'emblem', 'Naga Crimson Mythic', 'Naga merah legendaris puncak kekuasaan klan.',  'M', '#F43F5E', 'naga',    'naga',    1, true),
  ('emblem_m_2', 'emblem', 'Mahkota Singularitas','Mahkota tertinggi penguasa semesta Kyora.',     'M', '#FBBF24', 'mahkota', 'mahkota', 1, true),
  ('warna_m_1',  'warna',  'Crimson Naga',        'Pita warna merah darah naga Mythic.',           'M', '#BE123C', 'warna',   'warna',   1, true),
  ('warna_m_2',  'warna',  'Obsidian Ungu Emas',  'Pita warna ungu-gelap kerajaan tertinggi.',     'M', '#581C87', 'warna',   'warna',   1, true)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  description = EXCLUDED.description,
  rarity = EXCLUDED.rarity,
  color_hex = EXCLUDED.color_hex,
  symbol = EXCLUDED.symbol,
  icon = EXCLUDED.icon,
  weight = EXCLUDED.weight,
  is_active = EXCLUDED.is_active;

NOTIFY pgrst, 'reload schema';
