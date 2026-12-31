-- Tám ngôi sao bí mật: dán toàn bộ file này vào Supabase > SQL Editor rồi bấm Run.
-- Chạy lại nhiều lần cũng không sao, dữ liệu đang chơi vẫn giữ nguyên.
-- Dòng cuối sẽ hiện mã xáo lại. Đừng đưa mã đó lên GitHub.

-- 1. Bảng công khai: chỉ cho biết sao nào đã mở, không có tên.
create table if not exists public.ngoi_sao (
  sao   smallint primary key check (sao between 0 and 7),
  vong  bigint   not null default 0,
  da_mo boolean  not null default false
);
alter table public.ngoi_sao enable row level security;
revoke all on public.ngoi_sao from anon, authenticated;
grant select on public.ngoi_sao to anon, authenticated;
drop policy if exists "ai cung xem duoc" on public.ngoi_sao;
create policy "ai cung xem duoc" on public.ngoi_sao for select to anon, authenticated using (true);

-- 2. Schema riêng: ai bốc được tên ai và mã xáo lại. API không đọc được chỗ này.
create schema if not exists rieng;
revoke all on schema rieng from public, anon, authenticated;
-- Mỗi dòng là một người: sẽ bốc được tên ai, đang dùng máy nào, đã mở sao nào.
create table if not exists rieng.nguoi_choi (
  nguoi    text primary key,
  boc_duoc text not null unique,
  luot     text unique,
  sao      smallint unique,
  check (nguoi <> boc_duoc)
);
drop table if exists rieng.ten_trong_sao;  -- bảng của bản cũ
create table if not exists rieng.cau_hinh (
  id  boolean primary key default true check (id),
  vong bigint not null default 0,
  ma  text not null default substr(md5(gen_random_uuid()::text), 1, 8)
);
insert into rieng.cau_hinh default values on conflict do nothing;

-- 3. Xáo tên sao cho không ai trúng tên chính mình.
-- Muốn đổi danh sách thì sửa các tên ở đây (đủ 8), chạy lại file, rồi bấm "Xáo lại từ đầu".
create or replace function rieng.xao() returns void
language plpgsql set search_path = '' as $$
declare
  ds text[] := array['Zihu','Zisan','Yvy','Kim','KN','Tkhanh','HA','tqyn'];
  kq text[];
  v bigint;
begin
  -- Trộn đến khi không còn ai đứng đúng chỗ của mình (trung bình khoảng 3 lần).
  loop
    select array_agg(t order by gen_random_uuid()) into kq from unnest(ds) as t;
    exit when not exists (select 1 from generate_subscripts(ds, 1) as i where ds[i] = kq[i]);
  end loop;
  -- Supabase chặn UPDATE/DELETE không có WHERE khi gọi qua API, nên luôn ghi rõ điều kiện.
  update rieng.cau_hinh set vong = vong + 1 where id = true returning vong into v;
  delete from rieng.nguoi_choi where nguoi is not null;
  insert into rieng.nguoi_choi (nguoi, boc_duoc) select ds[i], kq[i] from generate_subscripts(ds, 1) as i;
  insert into public.ngoi_sao (sao, vong, da_mo)
    select n, v, false from generate_series(0, 7) as n
    on conflict (sao) do update set vong = excluded.vong, da_mo = false;
end $$;

-- 4. Các hàm mà trang web được gọi. p_luot là mã ngẫu nhiên của từng máy.
drop function if exists public.trang_thai();
create or replace function public.trang_thai(p_luot text default null) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'round', (select vong from rieng.cau_hinh),
    'used', (select coalesce(jsonb_agg(sao order by sao), '[]'::jsonb) from public.ngoi_sao where da_mo),
    'ds', (select jsonb_agg(jsonb_build_object('ten', nguoi, 'nhan', luot is not null) order by lower(nguoi)) from rieng.nguoi_choi),
    'toi', (select jsonb_build_object('nguoi', nguoi, 'sao', sao, 'ten', case when sao is not null then boc_duoc end)
            from rieng.nguoi_choi where luot = p_luot))
$$;

-- Nhận tên của mình. p_nguoi để trống nghĩa là trả tên lại (chỉ khi chưa bốc).
create or replace function public.nhan_ten(p_nguoi text, p_luot text, p_vong bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v bigint;
begin
  select vong into v from rieng.cau_hinh where id = true for update;
  if p_vong = v and length(p_luot) between 16 and 64
     and not exists (select 1 from rieng.nguoi_choi where luot = p_luot and sao is not null)
     and (p_nguoi is null or exists (select 1 from rieng.nguoi_choi where nguoi = p_nguoi and (luot is null or luot = p_luot))) then
    update rieng.nguoi_choi set luot = null where luot = p_luot;
    update rieng.nguoi_choi set luot = p_luot where nguoi = p_nguoi;
    update public.ngoi_sao set vong = v where sao = 0;  -- báo cho các máy khác qua Realtime
  end if;
  return public.trang_thai(p_luot);
end $$;

create or replace function public.mo_sao(p_sao int, p_luot text, p_vong bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v bigint; kq jsonb;
begin
  -- Khoá dòng này: mỗi lúc chỉ một người được mở, nên không ai trùng ai.
  select vong into v from rieng.cau_hinh where id = true for update;
  if p_vong = v and exists (select 1 from public.ngoi_sao where sao = p_sao and not da_mo) then
    update rieng.nguoi_choi set sao = p_sao where luot = p_luot and sao is null;
    if found then update public.ngoi_sao set da_mo = true where sao = p_sao; end if;
  end if;
  kq := public.trang_thai(p_luot);
  -- Gọi lại do rớt mạng thì vẫn nhận đúng tên cũ.
  if p_vong = v and (kq->'toi'->>'sao')::int = p_sao then kq := kq || jsonb_build_object('ten', kq->'toi'->'ten'); end if;
  return kq;
end $$;

create or replace function public.xao_lai(p_ma text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from rieng.cau_hinh where ma = trim(p_ma)) then
    perform pg_sleep(1);  -- làm chậm việc đoán mò
    return '{"sai": true}'::jsonb;
  end if;
  perform rieng.xao();
  return public.trang_thai();
end $$;

revoke execute on function rieng.xao() from public;
revoke execute on function public.trang_thai(text), public.nhan_ten(text, text, bigint), public.mo_sao(int, text, bigint), public.xao_lai(text) from public;
grant execute on function public.trang_thai(text), public.nhan_ten(text, text, bigint), public.mo_sao(int, text, bigint), public.xao_lai(text) to anon, authenticated;

-- 5. Xáo lần đầu, và bật Realtime để sao biến mất ngay trên mọi máy.
do $$ begin
  if not exists (select 1 from rieng.nguoi_choi) then perform rieng.xao(); end if;
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then create publication supabase_realtime; end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'ngoi_sao') then
    alter publication supabase_realtime add table public.ngoi_sao;
  end if;
end $$;

select ma as "Mã xáo lại (giữ riêng)" from rieng.cau_hinh;
