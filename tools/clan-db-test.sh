#!/usr/bin/env bash
# Uji constraint database Clan (tahap 1). Tidak butuh backend; hanya Postgres.
#   PSQL="psql -X -q -d kyora_test" bash tools/clan-db-test.sh
# Semua data uji dibuat di dalam transaksi dan dibatalkan (ROLLBACK) di akhir tiap uji.
set -u
PSQL="${PSQL:-psql -X -q -d postgres}"
pass=0; gagal=0
# uji "<nama>" "<harapan: ok|galat>" "<sql>" — sql dijalankan setelah data dasar uji.
DASAR="
INSERT INTO public.users(id,email,name) VALUES ('u1','u1@t.test','U1'),('u2','u2@t.test','U2'),('u3','u3@t.test','U3');
INSERT INTO public.clans(id,name,tag) VALUES ('00000000-0000-0000-0000-000000000001','Nebula','NEB');
INSERT INTO public.clans(id,name,tag) VALUES ('00000000-0000-0000-0000-000000000002','Aurora','AUR');
"
uji() {
  local nama="$1" harap="$2" sql="$3" out rc
  out=$($PSQL -v ON_ERROR_STOP=1 -c "BEGIN; $DASAR $sql ROLLBACK;" 2>&1); rc=$?
  if { [ "$harap" = ok ] && [ $rc -eq 0 ]; } || { [ "$harap" = galat ] && [ $rc -ne 0 ]; }; then
    echo "  LULUS  $nama"; pass=$((pass+1))
  else
    echo "  GAGAL  $nama (harapan $harap, rc=$rc)"; echo "$out" | tail -3 | sed 's/^/         /'; gagal=$((gagal+1))
  fi
}
C1=00000000-0000-0000-0000-000000000001
C2=00000000-0000-0000-0000-000000000002
echo "Constraint clans"
uji "nama duplikat (beda huruf) ditolak"   galat "INSERT INTO public.clans(name,tag) VALUES ('  nebula ','ZZZ');"
uji "tag duplikat (beda huruf) ditolak"    galat "INSERT INTO public.clans(name,tag) VALUES ('Lain','neb');"
uji "nama/tag clan bubar boleh dipakai ulang" ok "UPDATE public.clans SET status='disbanded', disbanded_at=now() WHERE id='$C1'; INSERT INTO public.clans(name,tag) VALUES ('Nebula','NEB');"
uji "nama terlalu pendek ditolak"          galat "INSERT INTO public.clans(name,tag) VALUES ('ab','ABC');"
uji "nama terlalu panjang ditolak"         galat "INSERT INTO public.clans(name,tag) VALUES (repeat('x',25),'ABC');"
uji "tag berkarakter terlarang ditolak"    galat "INSERT INTO public.clans(name,tag) VALUES ('Valid','A-B');"
uji "tag terlalu panjang ditolak"          galat "INSERT INTO public.clans(name,tag) VALUES ('Valid','ABCDEF');"
uji "tipe keanggotaan tidak sah ditolak"   galat "INSERT INTO public.clans(name,tag,membership_type) VALUES ('Valid','VAL','rahasia');"
uji "deskripsi > 300 ditolak"              galat "INSERT INTO public.clans(name,tag,description) VALUES ('Valid','VAL',repeat('x',301));"
uji "max_members di luar 1..200 ditolak"   galat "INSERT INTO public.clans(name,tag,max_members) VALUES ('Valid','VAL',0);"
echo "Constraint clan_members"
uji "satu user hanya satu clan"            galat "INSERT INTO public.clan_members(clan_id,user_id) VALUES ('$C1','u1'),('$C2','u1');"
uji "satu clan hanya satu leader"          galat "INSERT INTO public.clan_members(clan_id,user_id,role) VALUES ('$C1','u1','leader'),('$C1','u2','leader');"
uji "leader + member normal diterima"      ok    "INSERT INTO public.clan_members(clan_id,user_id,role) VALUES ('$C1','u1','leader'),('$C1','u2','member');"
uji "role tidak dikenal ditolak"           galat "INSERT INTO public.clan_members(clan_id,user_id,role) VALUES ('$C1','u1','raja');"
uji "user tidak ada ditolak (FK)"          galat "INSERT INTO public.clan_members(clan_id,user_id) VALUES ('$C1','tidak-ada');"
uji "hapus clan menghapus anggotanya"      ok    "INSERT INTO public.clan_members(clan_id,user_id) VALUES ('$C1','u1'); DELETE FROM public.clans WHERE id='$C1'; DO \$\$ BEGIN IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id='u1') THEN RAISE EXCEPTION 'anggota tersisa'; END IF; END \$\$;"
uji "hapus user menghapus keanggotaannya"  ok    "INSERT INTO public.clan_members(clan_id,user_id) VALUES ('$C1','u1'); DELETE FROM public.users WHERE id='u1'; DO \$\$ BEGIN IF EXISTS (SELECT 1 FROM public.clan_members WHERE user_id='u1') THEN RAISE EXCEPTION 'tersisa'; END IF; END \$\$;"
echo "Constraint request & invite"
uji "dua request terbuka sama ditolak"     galat "INSERT INTO public.clan_join_requests(clan_id,user_id) VALUES ('$C1','u1'),('$C1','u1');"
uji "request baru setelah ditolak boleh"   ok    "INSERT INTO public.clan_join_requests(clan_id,user_id,status) VALUES ('$C1','u1','rejected'); INSERT INTO public.clan_join_requests(clan_id,user_id) VALUES ('$C1','u1');"
uji "pesan request > 200 ditolak"          galat "INSERT INTO public.clan_join_requests(clan_id,user_id,message) VALUES ('$C1','u1',repeat('x',201));"
uji "invite ke diri sendiri ditolak"       galat "INSERT INTO public.clan_invites(clan_id,inviter_id,invitee_id) VALUES ('$C1','u1','u1');"
uji "dua invite terbuka sama ditolak"      galat "INSERT INTO public.clan_invites(clan_id,inviter_id,invitee_id) VALUES ('$C1','u1','u2'),('$C1','u3','u2');"
uji "invite sama setelah expired boleh"    ok    "INSERT INTO public.clan_invites(clan_id,inviter_id,invitee_id,status) VALUES ('$C1','u1','u2','expired'); INSERT INTO public.clan_invites(clan_id,inviter_id,invitee_id) VALUES ('$C1','u1','u2');"
echo "Settings & role"
uji "settings satu baris per clan"         galat "INSERT INTO public.clan_settings(clan_id) VALUES ('$C1'),('$C1');"
uji "permission berformat salah ditolak"   galat "INSERT INTO public.clan_role_permissions(role,permission) VALUES ('member','KICK!');"
uji "permission valid diterima"            ok    "INSERT INTO public.clan_role_permissions(role,permission) VALUES ('officer','custom_test_perm');"
echo "Akses"
for t in clans clan_roles clan_role_permissions clan_members clan_join_requests clan_invites clan_settings; do
  n=$($PSQL -Atc "SELECT count(*) FROM information_schema.role_table_grants WHERE table_name='$t' AND grantee IN ('anon','authenticated')")
  r=$($PSQL -Atc "SELECT relrowsecurity FROM pg_class WHERE relname='$t' AND relnamespace='public'::regnamespace")
  if [ "$n" = 0 ] && [ "$r" = t ]; then echo "  LULUS  $t: RLS aktif, anon/authenticated tanpa akses"; pass=$((pass+1)); else echo "  GAGAL  $t (grants=$n rls=$r)"; gagal=$((gagal+1)); fi
done
echo; echo "Hasil: $pass lulus, $gagal gagal"; [ $gagal -eq 0 ]
