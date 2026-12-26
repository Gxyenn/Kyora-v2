import 'package:flutter/material.dart';

/// Katalog Warna Nama gacha, disalin dari WarnaNama.kt Kyora Kotlin.
const katalogWarnaNama = <String, (String, List<Color>)>{
  'vb001': ('Kapas', [Color(0xFFF4F1EA)]),
  'vb002': ('Arang', [Color(0xFF8D93A5)]),
  'vb003': ('Ceri', [Color(0xFFFF4F6D)]),
  'vb004': ('Persik', [Color(0xFFFFB38A)]),
  'vb005': ('Mangga', [Color(0xFFFFC247)]),
  'vb006': ('Pisang', [Color(0xFFFFF08A)]),
  'vb007': ('Pandan', [Color(0xFF9BE15D)]),
  'vb008': ('Melon', [Color(0xFFB8F2B0)]),
  'vb009': ('Zamrud', [Color(0xFF34D399)]),
  'vb010': ('Pirus', [Color(0xFF2DD4BF)]),
  'vb011': ('Laguna', [Color(0xFF38BDF8)]),
  'vb012': ('Safir', [Color(0xFF4F7BFF)]),
  'vb013': ('Kobalt', [Color(0xFF7C9CFF)]),
  'vb014': ('Lilac', [Color(0xFFD8B4FE)]),
  'vb015': ('Plum', [Color(0xFFC084FC)]),
  'vb016': ('Fanta', [Color(0xFFFF8A3D)]),
  'vb017': ('Mawar', [Color(0xFFFB7185)]),
  'vb018': ('Stroberi', [Color(0xFFFF5C8A)]),
  'vb019': ('Karamel', [Color(0xFFD9A066)]),
  'vb020': ('Mocha', [Color(0xFFC4A484)]),
  've001': ('Senja Bali', [Color(0xFFFF7E5F), Color(0xFFFEB47B), Color(0xFFFF5F9E)]),
  've002': ('Laut Banda', [Color(0xFF0093E9), Color(0xFF80D0C7), Color(0xFF4F7BFF)]),
  've003': ('Kebun Teh', [Color(0xFF56AB2F), Color(0xFFA8E063), Color(0xFF3FD6A0)]),
  've004': ('Gulali', [Color(0xFFFF9A9E), Color(0xFFFAD0C4), Color(0xFFA18CD1)]),
  've005': ('Listrik Kota', [Color(0xFF00F2FE), Color(0xFF4FACFE), Color(0xFFB06BFF)]),
  've006': ('Jeruk Nipis', [Color(0xFFF9F871), Color(0xFFA8FF78), Color(0xFF3FD6A0)]),
  've007': ('Anggur Beku', [Color(0xFFC471F5), Color(0xFFA5E8FF), Color(0xFFFA71CD)]),
  've008': ('Kopi Susu', [Color(0xFFC79A6B), Color(0xFFF5E0C3), Color(0xFFA9754F)]),
  've009': ('Terumbu Karang', [Color(0xFFFF758C), Color(0xFFFFB199), Color(0xFF2DD4BF)]),
  've010': ('Malam Jakarta', [Color(0xFF5B86E5), Color(0xFFB06BFF), Color(0xFFFF6FB1)]),
  've011': ('Embun Pagi', [Color(0xFFD4FC79), Color(0xFF96E6A1), Color(0xFFA5E8FF)]),
  've012': ('Sirup Merah', [Color(0xFFFF416C), Color(0xFFFF9068), Color(0xFFFFD1DC)]),
  've013': ('Kristal Ungu', [Color(0xFF8E7CFF), Color(0xFFE0C3FC), Color(0xFF8EC5FC)]),
  've014': ('Sunset Pantai', [Color(0xFFF7971E), Color(0xFFFFD200), Color(0xFFFF6A88)]),
  've015': ('Daun Gugur', [Color(0xFFD1913C), Color(0xFFFFD194), Color(0xFFE5533D)]),
  've016': ('Ombak Mint', [Color(0xFF43E97B), Color(0xFF38F9D7), Color(0xFF4FACFE)]),
  've017': ('Kembang Api', [Color(0xFFFF0844), Color(0xFFFFB199), Color(0xFFFFE259)]),
  've018': ('Salju Biru', [Color(0xFFE6F0FF), Color(0xFF9EC5FF), Color(0xFFC2E9FB)]),
  've019': ('Neon Arcade', [Color(0xFFFF00CC), Color(0xFF00E5FF), Color(0xFFF9F871)]),
  've020': ('Buah Naga', [Color(0xFFEC008C), Color(0xFFFC6767), Color(0xFFFF9EE5)]),
  'vl001': ('Tahta Surya', [Color(0xFFFFF6B7), Color(0xFFFFC300), Color(0xFFFF7A00), Color(0xFFFFE259)]),
  'vl002': ('Lautan Abadi', [Color(0xFF00C6FF), Color(0xFF0072FF), Color(0xFF7CF0FF), Color(0xFFFFFFFF)]),
  'vl003': ('Api Leluhur', [Color(0xFFFF0000), Color(0xFFFF7300), Color(0xFFFFD500), Color(0xFFFF2E63)]),
  'vl004': ('Rimba Keramat', [Color(0xFF00FFA3), Color(0xFF03E1FF), Color(0xFFDCFF5C), Color(0xFF00C853)]),
  'vl005': ('Ratu Malam', [Color(0xFF8A2BE2), Color(0xFFFF00E5), Color(0xFF6A5BFF), Color(0xFFE9D5FF)]),
  'vl006': ('Berlian', [Color(0xFFFFFFFF), Color(0xFFB9F2FF), Color(0xFFE0C3FC), Color(0xFFFFF1F9)]),
  'vl007': ('Merah Kencana', [Color(0xFFFF1744), Color(0xFFFFD700), Color(0xFFFF6F61), Color(0xFFFFF3B0)]),
  'vl008': ('Kosmos', [Color(0xFF12C2E9), Color(0xFFC471ED), Color(0xFFF64F59), Color(0xFFFFE259)]),
  'vl009': ('Perak Rembulan', [Color(0xFFF5F7FA), Color(0xFFA8C0FF), Color(0xFFC3CFE2), Color(0xFFFFFFFF)]),
  'vl010': ('Sakura Abadi', [Color(0xFFFF77A9), Color(0xFFFFE0EC), Color(0xFFFF4D8D), Color(0xFFD8B4FE)]),
};

/// Id warna dari kode bingkai: `kb001,nc=vb001` atau `nc=vb001`.
String? idWarnaNama(String kode) {
  for (final token in kode.toLowerCase().split(',')) {
    final t = token.trim();
    if (t.startsWith('nc=')) return t.substring(3);
  }
  return null;
}

/// Nama pengguna dengan warna/gradasi hasil gacha.
class NamaWarna extends StatelessWidget {
  const NamaWarna(
    this.teks, {
    super.key,
    this.id,
    this.cadangan = Colors.white,
    this.ukuran = 14,
  });
  final String teks;
  final String? id;
  final Color cadangan;
  final double ukuran;

  @override
  Widget build(BuildContext context) {
    final warna = katalogWarnaNama[id]?.$2;
    final polos = warna == null || warna.length < 2;
    final isi = Text(
      teks,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: ukuran,
        fontWeight: FontWeight.w800,
        color: polos ? (warna?.first ?? cadangan) : Colors.white,
      ),
    );
    if (polos) return isi;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(colors: warna).createShader(r),
      child: isi,
    );
  }
}
