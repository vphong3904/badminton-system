const { pool } = require('../config/db');
const AppError = require('../utils/AppError');
const { phatChoPhong, phatChoNguoiDung } = require('../realtime/phat');
const { guiThongBao } = require('./notificationService');

const so = (v, ten='Mã') => { const n=Number(v); if(!Number.isSafeInteger(n)||n<=0) throw AppError.duLieuKhongHopLe(`${ten} không hợp lệ`); return n; };
const chuoi = (v, ten, max, batBuoc=true) => { const s=String(v??'').trim(); if((batBuoc&&!s)||s.length>max) throw AppError.duLieuKhongHopLe(`${ten} không hợp lệ (tối đa ${max} ký tự)`); return s||null; };
const capDo = (d) => { const tu=Number(d?.trinhDoTu??1), den=Number(d?.trinhDoDen??8); if(!Number.isInteger(tu)||!Number.isInteger(den)||tu<1||den>8||tu>den) throw AppError.duLieuKhongHopLe('Khoảng trình độ phải từ 1 đến 8 và mức đầu không lớn hơn mức cuối'); return [tu,den]; };
async function transaction(fn){ const c=await pool.getConnection(); try{await c.beginTransaction(); const r=await fn(c); await c.commit(); return r;}catch(e){try{await c.rollback();}catch{} throw e;}finally{c.release();} }
async function layCauHinh(c,key,macDinh){ const [[r]]=await c.query('SELECT GiaTri FROM CauHinhHeThong WHERE KhoaCauHinh=?',[key]); const n=Number(r?.GiaTri); return Number.isFinite(n)&&n>0?n:macDinh; }
async function taoPhong(c,loai,uid){ const [p]=await c.query('INSERT INTO PhongChat (Loai,TrangThai) VALUES (?,\'open\')',[loai]); await c.query("INSERT INTO ThanhVienPhong (MaPhong,MaNguoiDung,VaiTro,TrangThai) VALUES (?,?, 'owner','active')",[p.insertId,uid]); return p.insertId; }
async function thanhVien(c,phong,uid, lock=false){ const [[r]]=await c.query(`SELECT TrangThai AS TrangThai, VaiTro AS VaiTro FROM ThanhVienPhong WHERE MaPhong=? AND MaNguoiDung=? ${lock?'FOR UPDATE':''}`,[phong,uid]); return r; }
async function demThanhVien(c,phong){ const [[r]]=await c.query("SELECT COUNT(*) AS n FROM ThanhVienPhong WHERE MaPhong=? AND TrangThai='active'",[phong]); return Number(r.n); }
async function bao(c,uid,loai,tieuDe,noiDung,refType,refId){ if(uid) await guiThongBao(c,{maNguoiDung:uid,loai,tieuDe,noiDung,loaiThamChieu:refType,maThamChieu:refId,khoa:`${loai}:${refType}:${refId}:${uid}:${Date.now()}`}); }
async function thongTinBai(c,id){ const [[r]]=await c.query(`SELECT b.*, b.MaBai AS maBai,b.MaNguoiTao AS maNguoiTao,b.MaPhong AS maPhong,b.TrangThai AS trangThai,b.TieuDe AS tieuDe,b.SoNguoiCan AS soNguoiCan,b.NgayChoi AS ngayChoi,b.GioBatDau AS gioBatDau,b.GioKetThuc AS gioKetThuc FROM BaiTimNguoi b WHERE MaBai=?`,[id]); if(!r) throw AppError.khongTimThay('Không tìm thấy bài tìm người chơi'); return r; }
async function thongTinDoi(c,id,lock=false){ const [[r]]=await c.query(`SELECT d.*,d.MaDoi AS maDoi,d.MaTruongNhom AS maTruongNhom,d.MaPhong AS maPhong,d.TrangThai AS trangThai FROM DoiNhom d WHERE MaDoi=? ${lock?'FOR UPDATE':''}`,[id]); if(!r) throw AppError.khongTimThay('Không tìm thấy đội nhóm'); return r; }

// G11.E3/E4: số chỗ còn lại do BE tính (bài: soNguoiCan là TỔNG gồm cả chủ bài, thamGiaBai chặn khi đủ; nhóm: soThanhVienToiDa).
function boSungChoConLai(r){ const tong=Number(r.soNguoiCan??r.soThanhVienToiDa); return {...r,soChoConLai:Number.isFinite(tong)?Math.max(tong-Number(r.soThanhVien||0),0):null}; }

// ---------------------------------------------------------------------------
// G13 (Task 2) — bài gắn với CƠ SỞ: vị trí bài = vị trí cơ sở; liên kết đơn đã thanh toán + duyệt
// ---------------------------------------------------------------------------
const KHONG_CO_CHI_PHI = 'Tạm thời chưa có chi phí cụ thể';
const dinhDangTien = (n) => `${String(Math.round(Number(n) || 0)).replace(/\B(?=(\d{3})+(?!\d))/g, '.')}đ`;
const escLike = (s) => String(s).replace(/[\\%_]/g, (m) => `\\${m}`);
const LY_DO_DONG = ['du_nguoi', 'huy_bo'];
const lyDoDong = (v) => { const s = String(v ?? 'huy_bo'); if (!LY_DO_DONG.includes(s)) throw AppError.duLieuKhongHopLe('Lý do phải là du_nguoi hoặc huy_bo'); return s; };
// G13 — lọc khu vực (tỉnh/quận) và khung giờ cho danh sách cộng đồng.
const KHUNG_GIO_SQL = {
  sang: 'b.GioBatDau<\'12:00:00\'',
  chieu: '(b.GioBatDau>=\'12:00:00\' AND b.GioBatDau<\'17:00:00\')',
  toi: 'b.GioBatDau>=\'17:00:00\'',
};
const layKhuVuc = (q) => {
  const tinh = String(q.tinhThanh ?? '').trim(), quan = String(q.quanHuyen ?? '').trim();
  if (tinh.length > 80 || quan.length > 80) throw AppError.duLieuKhongHopLe('Tỉnh/quận tối đa 80 ký tự');
  if (quan && !tinh) throw AppError.duLieuKhongHopLe('Cần chọn Tỉnh/Thành phố trước khi chọn Quận/Huyện');
  return { tinh, quan };
};
// G17.D — khu vực đội nhóm là dạng chọn: ghép "<quận>, <tỉnh>" (không có quận → chỉ tên tỉnh) vào DoiNhom.KhuVuc (VARCHAR 150).
const khuVucTuForm = (d) => {
  const { tinh, quan } = layKhuVuc(d);
  if (!tinh) throw AppError.duLieuKhongHopLe('Vui lòng chọn Tỉnh/Thành phố');
  if (tinh.length > 60 || quan.length > 60) throw AppError.duLieuKhongHopLe('Tỉnh/quận tối đa 60 ký tự'); // 60+2+60 = 122 ≤ 150 (KhuVuc VARCHAR(150))
  const kv = quan ? `${quan}, ${tinh}` : tinh;
  return kv;
};
// Sửa đội: không gửi tinhThanh/quanHuyen → giữ khu vực cũ; gửi → ghép lại. Trường `khuVuc` chữ tự do không còn được nhận.
const khuVucCapNhat = (d, cu) => (d.tinhThanh === undefined && d.quanHuyen === undefined ? cu : khuVucTuForm(d));
// Tách ngược KhuVuc → { tinhThanh, quanHuyen }; không đúng dạng "<quận>, <tỉnh>" hoặc "<tỉnh>" → null (đội cũ gõ tay).
const tachKhuVuc = (kv) => {
  const s = String(kv ?? '').trim();
  if (!s) return { tinhThanh: null, quanHuyen: null };
  const ds = s.split(', ').map((x) => x.trim());
  if (ds.some((x) => !x) || ds.length > 2) return { tinhThanh: null, quanHuyen: null };
  return ds.length === 1 ? { tinhThanh: ds[0], quanHuyen: null } : { tinhThanh: ds[1], quanHuyen: ds[0] };
};
const layKhungGio = (q) => {
  const ds = [...new Set(String(q.khungGio ?? '').split(',').map((x) => x.trim()).filter(Boolean))];
  const sai = ds.find((x) => !KHUNG_GIO_SQL[x]);
  if (sai) throw AppError.duLieuKhongHopLe('Khung giờ phải là sang, chieu hoặc toi');
  return ds;
};
const toaDo = (q) => {
  if (q.viDo === undefined || q.kinhDo === undefined || q.viDo === '' || q.kinhDo === '') return null;
  const lat = Number(q.viDo), lng = Number(q.kinhDo);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) throw AppError.duLieuKhongHopLe('Tọa độ không hợp lệ');
  return [lat, lng];
};
const khoangCachSql = '(6371*ACOS(LEAST(1,COS(RADIANS(?))*COS(RADIANS(cs.ViDo))*COS(RADIANS(cs.KinhDo)-RADIANS(?))+SIN(RADIANS(?))*SIN(RADIANS(cs.ViDo)))))';
const phanTrang = (q) => {
  const gioiHan = Math.min(Math.max(parseInt(q.gioiHan, 10) || 10, 1), 30);
  const batDau = Math.max(parseInt(q.batDau, 10) || 0, 0);
  return { gioiHan, batDau };
};
const SAN_HOAT_DONG = "s.TrangThai='active' AND s.DaXoa=0";
const KHOA_NHOM = 'CASE WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat,d.MaDatSan) ELSE d.MaDatSan END';

// Đơn đủ điều kiện liên kết: của chính khách, đã được chủ sân duyệt (confirmed/checked_in), thanh toán thành công, chưa qua giờ kết thúc.
async function docDonLienKet(c, uid, khoa = null) {
  const [rows] = await c.query(
    `SELECT ${KHOA_NHOM} AS khoa, d.MaDatSan AS maDatSan, d.MaDon AS maDon, d.NgayChoi AS ngayChoi, d.GioBatDau AS gioBatDau,
            d.GioKetThuc AS gioKetThuc, d.TongTien AS tongTien, s.MaSan AS maSan, s.TenSan AS tenSan,
            cs.MaCoSo AS maCoSo, cs.TenCoSo AS tenCoSo, cs.DiaChi AS diaChi, cs.TinhThanh AS tinhThanh, cs.QuanHuyen AS quanHuyen
       FROM DatSan d
       JOIN San s ON s.MaSan=d.MaSan
       JOIN CoSo cs ON cs.MaCoSo=s.MaCoSo
       JOIN ThanhToan t ON t.MaDatSan=CASE WHEN d.MaLichCoDinh IS NULL THEN COALESCE(d.MaNhomDat,d.MaDatSan)
                                            ELSE (SELECT MIN(d2.MaDatSan) FROM DatSan d2 WHERE d2.MaLichCoDinh=d.MaLichCoDinh) END
      WHERE d.MaKhachHang=? AND d.TrangThai IN ('confirmed','checked_in') AND t.TrangThai='success'
        AND TIMESTAMP(d.NgayChoi,d.GioKetThuc)>NOW()
        ${khoa ? `AND ${KHOA_NHOM}=?` : ''}
      ORDER BY d.NgayChoi, d.GioBatDau, s.TenSan`, khoa ? [uid, khoa] : [uid]);
  const nhom = new Map();
  for (const r of rows) {
    const g = nhom.get(r.khoa) || { maDatSan: r.khoa, maDon: r.maDon, ngayChoi: r.ngayChoi, gioBatDau: r.gioBatDau, gioKetThuc: r.gioKetThuc, tongTien: 0, cacSan: [], maCoSo: r.maCoSo, tenCoSo: r.tenCoSo, diaChi: r.diaChi, tinhThanh: r.tinhThanh, quanHuyen: r.quanHuyen };
    if (Number(r.maDatSan) === Number(r.khoa)) g.maDon = r.maDon; // mã đơn hiển thị = đơn đầu nhóm
    if (String(r.gioBatDau) < String(g.gioBatDau)) g.gioBatDau = r.gioBatDau;
    if (String(r.gioKetThuc) > String(g.gioKetThuc)) g.gioKetThuc = r.gioKetThuc;
    g.tongTien += Number(r.tongTien);
    if (!g.cacSan.includes(r.tenSan)) g.cacSan.push(r.tenSan);
    nhom.set(r.khoa, g);
  }
  return [...nhom.values()].map((g) => ({ ...g, tenSan: g.cacSan.join(', '), chiPhi: `Tổng ${dinhDangTien(g.tongTien)} (theo đơn đặt sân)` }));
}

async function donDatSanChoBai(uid) {
  const cacDon = await docDonLienKet(pool, uid);
  if (!cacDon.length) return { donDatSan: [] };
  const [daCo] = await pool.query("SELECT MaDatSan FROM BaiTimNguoi WHERE MaDatSan IN (?) AND TrangThai IN ('open','full','closed')", [cacDon.map((d) => d.maDatSan)]);
  const set = new Set(daCo.map((x) => Number(x.MaDatSan)));
  return { donDatSan: cacDon.map(({ cacSan, ...d }) => ({ ...d, cacSan, daCoBai: set.has(Number(d.maDatSan)) })) };
}

async function timCoSoChoBai(query = {}) {
  const tk = String(query.tuKhoa ?? '').trim();
  if (tk.length > 100) throw AppError.duLieuKhongHopLe('Từ khóa tối đa 100 ký tự');
  const vt = toaDo(query);
  const gioiHan = Math.min(Math.max(parseInt(query.gioiHan, 10) || 20, 1), 50);
  const where = ["cs.TrangThai='active'", `EXISTS (SELECT 1 FROM San s WHERE s.MaCoSo=cs.MaCoSo AND ${SAN_HOAT_DONG})`], args = [];
  if (tk) { const p = `%${escLike(tk)}%`; where.push('(cs.TenCoSo LIKE ? OR cs.DiaChi LIKE ? OR cs.QuanHuyen LIKE ? OR cs.TinhThanh LIKE ?)'); args.push(p, p, p, p); }
  const [rows] = await pool.query(
    `SELECT cs.MaCoSo AS maCoSo, cs.TenCoSo AS tenCoSo, cs.DiaChi AS diaChi, cs.TinhThanh AS tinhThanh, cs.QuanHuyen AS quanHuyen,
            ${vt ? `ROUND(${khoangCachSql},1)` : 'NULL'} AS khoangCachKm
       FROM CoSo cs WHERE ${where.join(' AND ')}
      ORDER BY ${vt ? '(cs.ViDo IS NULL), khoangCachKm, ' : ''}cs.TenCoSo LIMIT ?`, [...(vt ? [vt[0], vt[1], vt[0]] : []), ...args, gioiHan]);
  return { coSo: rows };
}

async function cacSanCuaCoSo(maCoSo) {
  maCoSo = so(maCoSo, 'Mã cơ sở');
  const [[cs]] = await pool.query("SELECT MaCoSo FROM CoSo WHERE MaCoSo=? AND TrangThai='active'", [maCoSo]);
  if (!cs) throw AppError.khongTimThay('Cơ sở không tồn tại hoặc đang không hoạt động');
  const [rows] = await pool.query(`SELECT s.MaSan AS maSan, s.TenSan AS tenSan FROM San s WHERE s.MaCoSo=? AND ${SAN_HOAT_DONG} ORDER BY s.TenSan`, [maCoSo]);
  return { san: rows };
}

const gioHopLe = (v) => /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/.test(String(v)) && Number(String(v).slice(3, 5)) % 30 === 0;

// Quyết định nơi chơi + thời gian + chi phí của bài (backend là nguồn đúng).
//  - Có đơn (mới liên kết hoặc đã liên kết sẵn): cơ sở/ngày/giờ/sân/chi phí LẤY TỪ ĐƠN, bỏ qua giá trị client gửi.
//  - Không đơn: bắt buộc chọn cơ sở có trong hệ thống; sân (tùy chọn) phải thuộc cơ sở; khu vực suy ra từ cơ sở.
async function xacDinhNoiChoi(c, uid, d, truoc = null) {
  const truocDon = truoc?.MaDatSan ? Number(truoc.MaDatSan) : null;
  const yeuCauDon = d.maDatSan === undefined ? truocDon : (d.maDatSan ? so(d.maDatSan, 'Mã đơn đặt sân') : null);
  if (yeuCauDon && yeuCauDon === truocDon) {
    return { maDatSan: truocDon, maCoSo: truoc.MaCoSo, khuVuc: truoc.KhuVuc, tenSan: truoc.TenSan, ngayChoi: truoc.NgayChoi, gioBatDau: truoc.GioBatDau, gioKetThuc: truoc.GioKetThuc, chiPhi: truoc.ChiPhi, theoDon: true };
  }
  if (yeuCauDon) {
    const [don] = await docDonLienKet(c, uid, yeuCauDon);
    if (!don) throw AppError.khongDuQuyen('Chỉ liên kết đơn đặt sân của chính bạn đã thanh toán, đã được duyệt và chưa qua giờ chơi');
    const [[trung]] = await c.query("SELECT COUNT(*) AS n FROM BaiTimNguoi WHERE MaDatSan=? AND TrangThai IN ('open','full','closed') AND MaBai<>?", [yeuCauDon, truoc?.MaBai || 0]);
    if (Number(trung.n) > 0) throw AppError.biTrung('Đơn đặt sân này đã có bài tìm người');
    return { maDatSan: yeuCauDon, maCoSo: don.maCoSo, khuVuc: `${don.quanHuyen}, ${don.tinhThanh}`, tenSan: don.tenSan, ngayChoi: don.ngayChoi, gioBatDau: don.gioBatDau, gioKetThuc: don.gioKetThuc, chiPhi: don.chiPhi, theoDon: true };
  }
  const maCoSo = so(d.maCoSo ?? truoc?.MaCoSo, 'Cơ sở');
  const [[cs]] = await c.query(`SELECT cs.MaCoSo, cs.TinhThanh, cs.QuanHuyen FROM CoSo cs WHERE cs.MaCoSo=? AND cs.TrangThai='active' AND EXISTS (SELECT 1 FROM San s WHERE s.MaCoSo=cs.MaCoSo AND ${SAN_HOAT_DONG})`, [maCoSo]);
  if (!cs) throw AppError.duLieuKhongHopLe('Chỉ được chọn cơ sở đang hoạt động trong hệ thống');
  let tenSan = truoc && Number(truoc.MaCoSo) === maCoSo ? truoc.TenSan : null;
  if (d.maSan !== undefined) {
    const ids = [...new Set((Array.isArray(d.maSan) ? d.maSan : []).map((x) => so(x, 'Mã sân')))];
    if (ids.length > 20) throw AppError.duLieuKhongHopLe('Chọn tối đa 20 sân');
    if (!ids.length) tenSan = null;
    else {
      const [sans] = await c.query(`SELECT s.TenSan FROM San s WHERE s.MaCoSo=? AND ${SAN_HOAT_DONG} AND s.MaSan IN (?) ORDER BY s.TenSan`, [maCoSo, ids]);
      if (sans.length !== ids.length) throw AppError.duLieuKhongHopLe('Có sân không thuộc cơ sở đã chọn');
      tenSan = sans.map((x) => x.TenSan).join(', ');
    }
  }
  const ngayChoi = d.ngayChoi ?? truoc?.NgayChoi, gioBatDau = d.gioBatDau ?? truoc?.GioBatDau, gioKetThuc = d.gioKetThuc ?? truoc?.GioKetThuc;
  if (!gioHopLe(gioBatDau) || !gioHopLe(gioKetThuc) || String(gioBatDau).slice(0, 5) >= String(gioKetThuc).slice(0, 5)) throw AppError.duLieuKhongHopLe('Giờ bắt đầu/kết thúc phải đúng bội 30 phút và kết thúc sau bắt đầu');
  const max = await layCauHinh(c, 'community_post_max_days', 60);
  const [[ngay]] = await c.query('SELECT DATEDIFF(?,CURDATE()) AS soNgay, (TIMESTAMP(?,?)>NOW()) AS chuaQua', [ngayChoi, ngayChoi, gioKetThuc]);
  if (!ngay || ngay.soNgay == null || ngay.soNgay < 0 || ngay.soNgay > max) throw AppError.duLieuKhongHopLe(`Ngày chơi phải trong hôm nay đến ${max} ngày tới`);
  if (!Number(ngay.chuaQua)) throw AppError.duLieuKhongHopLe('Giờ chơi đã qua, vui lòng chọn lại');
  // Không nhập chi phí → hệ thống ghi chữ mặc định. Bỏ liên kết đơn thì không giữ chi phí theo đơn cũ.
  let chiPhi = d.chiPhi === undefined ? (truoc && !truocDon ? truoc.ChiPhi : null) : chuoi(d.chiPhi, 'Chi phí', 100, false);
  if (!chiPhi) chiPhi = KHONG_CO_CHI_PHI;
  return { maDatSan: null, maCoSo, khuVuc: `${cs.QuanHuyen}, ${cs.TinhThanh}`, tenSan, ngayChoi, gioBatDau, gioKetThuc, chiPhi, theoDon: false };
}

// G8.3 + G13 — bài tìm người chơi
async function lietKeBai(query = {}, uid = null) {
  // Bài tự biến mất khi qua giờ kết thúc, khi đủ người (full) hoặc khi chủ bài đóng/hủy (chỉ lấy 'open').
  const where = ["b.TrangThai='open'", 'TIMESTAMP(b.NgayChoi,b.GioKetThuc)>NOW()'], args = [];
  const tk = String(query.tuKhoa ?? query.tieuDe ?? '').trim();
  if (tk.length > 150) throw AppError.duLieuKhongHopLe('Từ khóa tìm kiếm tối đa 150 ký tự');
  if (tk) { const p = `%${escLike(tk)}%`; where.push('(b.TieuDe LIKE ? OR b.KhuVuc LIKE ? OR cs.TenCoSo LIKE ? OR b.TenSan LIKE ?)'); args.push(p, p, p, p); }
  if (query.khuVuc) { where.push('b.KhuVuc LIKE ?'); args.push(`%${escLike(String(query.khuVuc).trim().slice(0, 150))}%`); }
  if (query.trinhDoTu !== undefined || query.trinhDoDen !== undefined) {
    const tu = Number(query.trinhDoTu ?? 1), den = Number(query.trinhDoDen ?? 8);
    if (!Number.isInteger(tu) || !Number.isInteger(den) || tu < 1 || den > 8 || tu > den) throw AppError.duLieuKhongHopLe('Khoảng trình độ không hợp lệ');
    where.push('b.TrinhDoTu<=? AND b.TrinhDoDen>=?'); args.push(den, tu);
  } else if (query.trinhDo !== undefined && query.trinhDo !== '') {
    const lv = Number(query.trinhDo);
    if (!Number.isInteger(lv) || lv < 1 || lv > 8) throw AppError.duLieuKhongHopLe('Trình độ không hợp lệ');
    where.push('b.TrinhDoTu<=? AND b.TrinhDoDen>=?'); args.push(lv, lv);
  }
  if (query.ngay) { where.push('b.NgayChoi=?'); args.push(query.ngay); }
  // Khu vực: bài có cơ sở thì so đúng cột của cơ sở; bài cũ chưa có cơ sở thì tìm chữ trong KhuVuc.
  const { tinh, quan } = layKhuVuc(query);
  if (tinh) { where.push('((b.MaCoSo IS NOT NULL AND cs.TinhThanh=?) OR (b.MaCoSo IS NULL AND b.KhuVuc LIKE ?))'); args.push(tinh, `%${escLike(tinh)}%`); }
  if (quan) { where.push('((b.MaCoSo IS NOT NULL AND cs.QuanHuyen=?) OR (b.MaCoSo IS NULL AND b.KhuVuc LIKE ?))'); args.push(quan, `%${escLike(quan)}%`); }
  const khung = layKhungGio(query);
  if (khung.length) where.push(`(${khung.map((k) => KHUNG_GIO_SQL[k]).join(' OR ')})`);
  // Có vị trí (người dùng bật quyền vị trí) → gần nhà trước (theo vị trí CƠ SỞ của bài); không có → mới đăng trước.
  const vt = toaDo(query);
  const { gioiHan, batDau } = phanTrang(query);
  const [rows] = await pool.query(
    `SELECT b.MaBai AS maBai,b.MaNguoiTao AS maNguoiTao,b.MaPhong AS maPhong,b.TieuDe AS tieuDe,b.MoTa AS moTa,b.TrinhDoTu AS trinhDoTu,b.TrinhDoDen AS trinhDoDen,
            b.SoNguoiCan AS soNguoiCan,b.NgayChoi AS ngayChoi,b.GioBatDau AS gioBatDau,b.GioKetThuc AS gioKetThuc,b.KhuVuc AS khuVuc,b.ChiPhi AS chiPhi,
            b.MaDatSan AS maDatSan,b.AnhBia AS anhBia,b.TrangThai AS trangThai,b.NgayTao AS ngayTao,
            b.MaCoSo AS maCoSo,cs.TenCoSo AS tenCoSo,b.TenSan AS tenSan,
            ${vt ? `ROUND(${khoangCachSql},1)` : 'NULL'} AS khoangCachKm,
            nd.HoTen AS tenNguoiTao,nd.AnhDaiDien AS anhNguoiTao,
            (SELECT COUNT(*) FROM ThanhVienPhong tv WHERE tv.MaPhong=b.MaPhong AND tv.TrangThai='active') AS soThanhVien,
            (SELECT TrangThai FROM ThanhVienPhong tv WHERE tv.MaPhong=b.MaPhong AND tv.MaNguoiDung=? LIMIT 1) AS trangThaiCuaToi
       FROM BaiTimNguoi b
       JOIN NguoiDung nd ON nd.MaNguoiDung=b.MaNguoiTao
       LEFT JOIN CoSo cs ON cs.MaCoSo=b.MaCoSo
      WHERE ${where.join(' AND ')}
      ORDER BY ${vt ? '(cs.ViDo IS NULL), khoangCachKm, ' : ''}b.NgayTao DESC, b.MaBai DESC
      LIMIT ? OFFSET ?`,
    [...(vt ? [vt[0], vt[1], vt[0]] : []), uid || 0, ...args, gioiHan + 1, batDau]);
  const coTiepTheo = rows.length > gioiHan;
  const trang = rows.slice(0, gioiHan);
  return { baiTimNguoi: trang.map(boSungChoConLai), coTiepTheo, batDauTiep: batDau + trang.length, theoViTri: Boolean(vt) };
}


async function layBai(uid,id){ id=so(id,'Mã bài'); const [[r]]=await pool.query(`SELECT b.*,b.MaBai AS maBai,b.MaNguoiTao AS maNguoiTao,b.MaPhong AS maPhong,b.TrangThai AS trangThai,b.TieuDe AS tieuDe,b.MoTa AS moTa,b.TrinhDoTu AS trinhDoTu,b.TrinhDoDen AS trinhDoDen,b.SoNguoiCan AS soNguoiCan,b.NgayChoi AS ngayChoi,b.GioBatDau AS gioBatDau,b.GioKetThuc AS gioKetThuc,b.KhuVuc AS khuVuc,b.ChiPhi AS chiPhi,b.MaDatSan AS maDatSan,b.AnhBia AS anhBia,(SELECT COUNT(*) FROM ThanhVienPhong tv WHERE tv.MaPhong=b.MaPhong AND tv.TrangThai='active') AS soThanhVien,b.NgayTao AS ngayTao,nd.HoTen AS tenNguoiTao,nd.AnhDaiDien AS anhNguoiTao,DATE_FORMAT(TIMESTAMP(b.NgayChoi,b.GioKetThuc),'%Y-%m-%d %H:%i:%s') AS hanTuyen,cs.MaCoSo AS maCoSo,cs.TenCoSo AS tenCoSo,cs.DiaChi AS diaChiCoSo,COALESCE(b.TenSan,s.TenSan) AS tenSan FROM BaiTimNguoi b JOIN NguoiDung nd ON nd.MaNguoiDung=b.MaNguoiTao LEFT JOIN DatSan ds ON ds.MaDatSan=b.MaDatSan LEFT JOIN San s ON s.MaSan=ds.MaSan LEFT JOIN CoSo cs ON cs.MaCoSo=COALESCE(b.MaCoSo,s.MaCoSo) WHERE b.MaBai=? AND b.TrangThai<>'removed' AND b.TrangThai<>'hidden'`,[id]); if(!r)throw AppError.khongTimThay('Bài không tồn tại hoặc không còn hiển thị'); const [members]=await pool.query(`SELECT tv.MaNguoiDung AS maNguoiDung,nd.HoTen AS hoTen,nd.AnhDaiDien AS anhDaiDien,tv.VaiTro AS vaiTro,tv.NgayVao AS ngayVao FROM ThanhVienPhong tv JOIN NguoiDung nd ON nd.MaNguoiDung=tv.MaNguoiDung WHERE tv.MaPhong=? AND tv.TrangThai='active' ORDER BY tv.VaiTro='owner' DESC,tv.NgayVao`,[r.maPhong]); const mine=uid?await thanhVien(pool,r.maPhong,uid):null; return {...boSungChoConLai(r),thanhVien:members,trangThaiThanhVien:mine?.TrangThai||null}; }
async function taoBai(uid, d) {
  const [lvTu, lvDen] = capDo(d);
  const title = chuoi(d.tieuDe, 'Tiêu đề', 150);
  const soCan = Number(d.soNguoiCan);
  if (!Number.isInteger(soCan) || soCan < 1 || soCan > 20) throw AppError.duLieuKhongHopLe('Số người cần từ 1 đến 20');
  return transaction(async (c) => {
    const max = await layCauHinh(c, 'community_max_open_posts', 5);
    const [[count]] = await c.query("SELECT COUNT(*) AS n FROM BaiTimNguoi WHERE MaNguoiTao=? AND TrangThai IN ('open','full')", [uid]);
    if (Number(count.n) >= max) throw AppError.biTrung(`Bạn chỉ được có tối đa ${max} bài đang mở`);
    const nc = await xacDinhNoiChoi(c, uid, d);
    const phong = await taoPhong(c, 'player_post', uid);
    const [r] = await c.query(
      `INSERT INTO BaiTimNguoi (MaNguoiTao,MaPhong,TieuDe,MoTa,TrinhDoTu,TrinhDoDen,SoNguoiCan,NgayChoi,GioBatDau,GioKetThuc,KhuVuc,ChiPhi,MaDatSan,MaCoSo,TenSan,AnhBia)
       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
      [uid, phong, title, chuoi(d.moTa, 'Mô tả', 5000, false), lvTu, lvDen, soCan, nc.ngayChoi, nc.gioBatDau, nc.gioKetThuc, nc.khuVuc, nc.chiPhi, nc.maDatSan, nc.maCoSo, nc.tenSan, chuoi(d.anhBia, 'Ảnh bìa', 255, false)]);
    return { maBai: r.insertId, maPhong: phong };
  });
}

async function thamGiaBai(uid,id){id=so(id,'Mã bài');return transaction(async c=>{const b=await thongTinBai(c,id); const [[lock]]=await c.query('SELECT MaBai FROM BaiTimNguoi WHERE MaBai=? FOR UPDATE',[id]); if(b.trangThai!=='open')throw AppError.biTrung('Bài không còn nhận người tham gia','INVALID_STATE'); const tv=await thanhVien(c,b.maPhong,uid,true); if(tv?.TrangThai==='active')throw AppError.biTrung('Bạn đã tham gia bài này'); const n=await demThanhVien(c,b.maPhong); if(n>=Number(b.soNguoiCan))throw AppError.biTrung('Bài đã đủ người'); if(tv)await c.query("UPDATE ThanhVienPhong SET TrangThai='active',VaiTro='member',NgayVao=NOW(),NgayRoi=NULL WHERE MaPhong=? AND MaNguoiDung=?",[b.maPhong,uid]); else await c.query("INSERT INTO ThanhVienPhong (MaPhong,MaNguoiDung,VaiTro,TrangThai) VALUES (?,?,'member','active')",[b.maPhong,uid]); const n2=n+1; if(n2>=Number(b.soNguoiCan))await c.query("UPDATE BaiTimNguoi SET TrangThai='full' WHERE MaBai=?",[id]); await bao(c,b.maNguoiTao,'post_joined','Có người tham gia bài tìm người',`Một người chơi vừa tham gia bài "${b.tieuDe}".`,'player_post',id); return {maBai:id,maPhong:b.maPhong,soThanhVien:n2,trangThai:n2>=Number(b.soNguoiCan)?'full':'open'};});}
async function roiBai(uid,id){id=so(id,'Mã bài');let out;out=await transaction(async c=>{const b=await thongTinBai(c,id); if(b.maNguoiTao===uid)throw AppError.khongDuQuyen('Chủ bài không thể rời; hãy hủy bài'); const tv=await thanhVien(c,b.maPhong,uid,true); if(!tv||tv.TrangThai!=='active')throw AppError.khongTimThay('Bạn không phải thành viên đang hoạt động'); await c.query("UPDATE ThanhVienPhong SET TrangThai='left',NgayRoi=NOW() WHERE MaPhong=? AND MaNguoiDung=?",[b.maPhong,uid]); if(b.trangThai==='full')await c.query("UPDATE BaiTimNguoi SET TrangThai='open' WHERE MaBai=?",[id]); await bao(c,b.maNguoiTao,'post_left','Thành viên đã rời bài',`Một thành viên đã rời bài "${b.tieuDe}".`,'player_post',id);return {maBai:id,trangThai:'left'};}); return out;}
async function suaBai(uid, id, d) {
  id = so(id, 'Mã bài');
  return transaction(async (c) => {
    const b = await thongTinBai(c, id);
    if (b.maNguoiTao !== uid) throw AppError.khongDuQuyen();
    if (!['open', 'full', 'closed'].includes(b.trangThai)) throw AppError.biTrung('Không thể sửa bài ở trạng thái này', 'INVALID_STATE');
    const title = chuoi(d.tieuDe ?? b.TieuDe, 'Tiêu đề', 150);
    const [a, z] = capDo({ trinhDoTu: d.trinhDoTu ?? b.TrinhDoTu, trinhDoDen: d.trinhDoDen ?? b.TrinhDoDen });
    const soCan = Number(d.soNguoiCan ?? b.soNguoiCan), n = await demThanhVien(c, b.maPhong);
    if (!Number.isInteger(soCan) || soCan < 1 || soCan > 20 || soCan < n) throw AppError.duLieuKhongHopLe('Số người cần không được nhỏ hơn số thành viên hiện tại (và tối đa 20)');
    const nc = await xacDinhNoiChoi(c, uid, d, b);
    const trangThai = b.trangThai === 'closed' ? 'closed' : (n >= soCan ? 'full' : 'open');
    await c.query(
      `UPDATE BaiTimNguoi SET TieuDe=?,MoTa=?,TrinhDoTu=?,TrinhDoDen=?,SoNguoiCan=?,NgayChoi=?,GioBatDau=?,GioKetThuc=?,KhuVuc=?,ChiPhi=?,MaDatSan=?,MaCoSo=?,TenSan=?,AnhBia=?,TrangThai=? WHERE MaBai=?`,
      [title, d.moTa === undefined ? b.MoTa : chuoi(d.moTa, 'Mô tả', 5000, false), a, z, soCan, nc.ngayChoi, nc.gioBatDau, nc.gioKetThuc, nc.khuVuc, nc.chiPhi, nc.maDatSan, nc.maCoSo, nc.tenSan, d.anhBia === undefined ? b.AnhBia : chuoi(d.anhBia, 'Ảnh bìa', 255, false), trangThai, id]);
    const doi = String(nc.ngayChoi) !== String(b.NgayChoi) || String(nc.gioBatDau) !== String(b.GioBatDau) || String(nc.gioKetThuc) !== String(b.GioKetThuc) || Number(nc.maCoSo) !== Number(b.MaCoSo);
    if (doi) {
      const [members] = await c.query("SELECT MaNguoiDung FROM ThanhVienPhong WHERE MaPhong=? AND TrangThai='active' AND VaiTro='member'", [b.maPhong]);
      for (const m of members) await bao(c, m.MaNguoiDung, 'system', 'Bài tìm người đã thay đổi lịch', `Bài "${title}" đã thay đổi ngày giờ hoặc địa điểm chơi.`, 'player_post', id);
    }
    return { maBai: id, trangThai };
  });
}

async function chuBai(uid,id){const b=await thongTinBai(pool,id);if(b.maNguoiTao!==uid)throw AppError.khongDuQuyen();return b;}
async function dongMoBai(uid,id,dong){return transaction(async c=>{const b=await thongTinBai(c,id);if(b.maNguoiTao!==uid)throw AppError.khongDuQuyen();if(!['open','full','closed'].includes(b.trangThai))throw AppError.biTrung('Trạng thái bài không cho phép thao tác','INVALID_STATE');if(dong){await c.query("UPDATE BaiTimNguoi SET TrangThai='closed' WHERE MaBai=?",[id]);return {trangThai:'closed'};}const n=await demThanhVien(c,b.maPhong);if(n>=b.soNguoiCan)throw AppError.biTrung('Bài đã đủ người, không thể mở tuyển');const [[dt]]=await c.query('SELECT NgayChoi FROM BaiTimNguoi WHERE MaBai=?',[id]);const [[valid]]=await c.query('SELECT ? >= CURDATE() AS hopLe',[dt.NgayChoi]);if(!valid.hopLe)throw AppError.biTrung('Ngày chơi đã qua','INVALID_STATE');await c.query("UPDATE BaiTimNguoi SET TrangThai='open' WHERE MaBai=?",[id]);return {trangThai:'open'};});}
async function huyBai(uid, id, lyDo) {
  const ly = lyDoDong(lyDo);
  return transaction(async (c) => {
    const b = await thongTinBai(c, id);
    if (b.maNguoiTao !== uid) throw AppError.khongDuQuyen();
    if (['cancelled', 'ended', 'removed'].includes(b.trangThai)) throw AppError.biTrung('Bài đã kết thúc hoặc bị hủy', 'INVALID_STATE');
    // Xóa vì đủ người → ended; xóa vì hủy bỏ → cancelled. Cả hai biến mất khỏi danh sách, phòng chat chuyển chỉ xem.
    const trangThai = ly === 'du_nguoi' ? 'ended' : 'cancelled';
    await c.query('UPDATE BaiTimNguoi SET TrangThai=?,LyDoDong=? WHERE MaBai=?', [trangThai, ly, id]);
    await c.query("UPDATE PhongChat SET TrangThai='readonly' WHERE MaPhong=?", [b.maPhong]);
    const [members] = await c.query("SELECT MaNguoiDung FROM ThanhVienPhong WHERE MaPhong=? AND TrangThai='active' AND MaNguoiDung<>?", [b.maPhong, uid]);
    for (const m of members) {
      if (ly === 'du_nguoi') await bao(c, m.MaNguoiDung, 'post_ended', 'Bài tìm người đã đủ người', `Bài "${b.tieuDe}" đã đủ người và được chủ bài đóng.`, 'player_post', id);
      else await bao(c, m.MaNguoiDung, 'post_cancelled', 'Bài tìm người đã bị hủy', `Bài "${b.tieuDe}" đã bị chủ bài hủy.`, 'player_post', id);
    }
    return { maBai: id, trangThai, lyDo: ly, maPhong: b.maPhong };
  });
}

async function xoaThanhVienBai(uid,id,memberId){id=so(id,'Mã bài');memberId=so(memberId,'Mã thành viên');return transaction(async c=>{const b=await thongTinBai(c,id);if(b.maNguoiTao!==uid)throw AppError.khongDuQuyen();if(memberId===uid)throw AppError.duLieuKhongHopLe('Không thể tự xóa chủ bài');const tv=await thanhVien(c,b.maPhong,memberId,true);if(!tv||tv.TrangThai!=='active')throw AppError.khongTimThay('Thành viên không tồn tại');await c.query("UPDATE ThanhVienPhong SET TrangThai='removed',NgayRoi=NOW() WHERE MaPhong=? AND MaNguoiDung=?",[b.maPhong,memberId]);if(b.trangThai==='full')await c.query("UPDATE BaiTimNguoi SET TrangThai='open' WHERE MaBai=?",[id]);await bao(c,memberId,'member_removed','Bạn đã bị xóa khỏi bài tìm người',`Bạn đã bị chủ bài xóa khỏi "${b.tieuDe}".`,'player_post',id);return {maBai:id,maNguoiDung:memberId};});}
async function cuaToiBai(uid){const [rows]=await pool.query(`SELECT b.MaBai AS maBai,b.TieuDe AS tieuDe,b.TrangThai AS trangThai,b.NgayChoi AS ngayChoi,b.GioBatDau AS gioBatDau,b.GioKetThuc AS gioKetThuc,b.KhuVuc AS khuVuc,b.TenSan AS tenSan,b.AnhBia AS anhBia,b.SoNguoiCan AS soNguoiCan,b.TrinhDoTu AS trinhDoTu,b.TrinhDoDen AS trinhDoDen,b.MaCoSo AS maCoSo,cs.TenCoSo AS tenCoSo,(SELECT COUNT(*) FROM ThanhVienPhong t2 WHERE t2.MaPhong=b.MaPhong AND t2.TrangThai='active') AS soThanhVien,b.MaPhong AS maPhong,tv.VaiTro AS vaiTro,tv.TrangThai AS trangThaiThanhVien FROM BaiTimNguoi b JOIN ThanhVienPhong tv ON tv.MaPhong=b.MaPhong AND tv.MaNguoiDung=? LEFT JOIN CoSo cs ON cs.MaCoSo=b.MaCoSo WHERE b.TrangThai NOT IN ('removed','hidden') AND tv.TrangThai IN ('active','left') ORDER BY b.NgayTao DESC`,[uid]);return {baiTimNguoi:rows};}

// G8.4 — đội nhóm
async function lietKeDoi(query = {}, uid = null) {
  const w = ["d.TrangThai='active'"], a = [];
  const tk = String(query.tuKhoa ?? '').trim();
  if (tk.length > 150) throw AppError.duLieuKhongHopLe('Từ khóa tìm kiếm tối đa 150 ký tự');
  if (tk) { const p = `%${escLike(tk)}%`; w.push('(d.TenNhom LIKE ? OR d.KhuVuc LIKE ?)'); a.push(p, p); }
  if (query.khuVuc) { w.push('d.KhuVuc LIKE ?'); a.push(`%${escLike(String(query.khuVuc).slice(0, 150))}%`); }
  if (query.trinhDoTu !== undefined || query.trinhDoDen !== undefined) {
    const tu = Number(query.trinhDoTu ?? 1), den = Number(query.trinhDoDen ?? 8);
    if (!Number.isInteger(tu) || !Number.isInteger(den) || tu < 1 || den > 8 || tu > den) throw AppError.duLieuKhongHopLe('Khoảng trình độ không hợp lệ');
    w.push('d.TrinhDoTu<=? AND d.TrinhDoDen>=?'); a.push(den, tu);
  } else if (query.trinhDo) {
    const lv = Number(query.trinhDo);
    if (!Number.isInteger(lv) || lv < 1 || lv > 8) throw AppError.duLieuKhongHopLe('Trình độ không hợp lệ');
    w.push('d.TrinhDoTu<=? AND d.TrinhDoDen>=?'); a.push(lv, lv);
  }
  // Khu vực nhóm là chữ tự nhập → tìm chữ tỉnh/quận trong KhuVuc.
  const kv = layKhuVuc(query);
  if (kv.tinh) { w.push('d.KhuVuc LIKE ?'); a.push(`%${escLike(kv.tinh)}%`); }
  if (kv.quan) { w.push('d.KhuVuc LIKE ?'); a.push(`%${escLike(kv.quan)}%`); }
  const { gioiHan, batDau } = phanTrang(query);
  const [rows] = await pool.query(
    `SELECT d.MaDoi AS maDoi,d.MaTruongNhom AS maTruongNhom,d.MaPhong AS maPhong,d.TenNhom AS tenNhom,d.AnhDaiDien AS anhDaiDien,d.MoTa AS moTa,d.KhuVuc AS khuVuc,
            d.TrinhDoTu AS trinhDoTu,d.TrinhDoDen AS trinhDoDen,d.SoThanhVienToiDa AS soThanhVienToiDa,d.CheDoThamGia AS cheDoThamGia,d.TrangThai AS trangThai,d.NgayTao AS ngayTao,
            tn.HoTen AS tenTruongNhom,tn.AnhDaiDien AS anhTruongNhom,
            (SELECT COUNT(*) FROM ThanhVienPhong tv WHERE tv.MaPhong=d.MaPhong AND tv.TrangThai='active') AS soThanhVien,
            (SELECT TrangThai FROM ThanhVienPhong tv WHERE tv.MaPhong=d.MaPhong AND tv.MaNguoiDung=? LIMIT 1) AS trangThaiCuaToi,
            (SELECT VaiTro FROM ThanhVienPhong tv WHERE tv.MaPhong=d.MaPhong AND tv.MaNguoiDung=? AND tv.TrangThai='active' LIMIT 1) AS vaiTroCuaToi
       FROM DoiNhom d JOIN NguoiDung tn ON tn.MaNguoiDung=d.MaTruongNhom
      WHERE ${w.join(' AND ')} ORDER BY d.NgayTao DESC, d.MaDoi DESC LIMIT ? OFFSET ?`,
    [uid || 0, uid || 0, ...a, gioiHan + 1, batDau]);
  const coTiepTheo = rows.length > gioiHan;
  const trang = rows.slice(0, gioiHan);
  return { doiNhom: trang.map((r) => ({ ...boSungChoConLai(r), ...tachKhuVuc(r.khuVuc) })), coTiepTheo, batDauTiep: batDau + trang.length };
}

async function layDoi(uid,id){id=so(id,'Mã đội');const [[d]]=await pool.query(`SELECT d.*,d.MaDoi AS maDoi,d.MaTruongNhom AS maTruongNhom,d.MaPhong AS maPhong,d.TrangThai AS trangThai,d.TenNhom AS tenNhom,d.AnhDaiDien AS anhDaiDien,d.MoTa AS moTa,d.KhuVuc AS khuVuc,d.TrinhDoTu AS trinhDoTu,d.TrinhDoDen AS trinhDoDen,d.CheDoThamGia AS cheDoThamGia,d.NoiQuy AS noiQuy,d.NgayTao AS ngayTao,tn.HoTen AS tenTruongNhom,tn.AnhDaiDien AS anhTruongNhom,d.SoThanhVienToiDa AS soThanhVienToiDa,(SELECT COUNT(*) FROM ThanhVienPhong tv WHERE tv.MaPhong=d.MaPhong AND tv.TrangThai='active') AS soThanhVien FROM DoiNhom d JOIN NguoiDung tn ON tn.MaNguoiDung=d.MaTruongNhom WHERE d.MaDoi=? AND d.TrangThai NOT IN ('removed','hidden')`,[id]);if(!d)throw AppError.khongTimThay('Đội nhóm không tồn tại hoặc không còn hiển thị');const [members]=await pool.query(`SELECT tv.MaNguoiDung AS maNguoiDung,nd.HoTen AS hoTen,nd.AnhDaiDien AS anhDaiDien,tv.VaiTro AS vaiTro,tv.NgayVao AS ngayVao FROM ThanhVienPhong tv JOIN NguoiDung nd ON nd.MaNguoiDung=tv.MaNguoiDung WHERE tv.MaPhong=? AND tv.TrangThai='active' ORDER BY tv.VaiTro='owner' DESC,tv.NgayVao`,[d.maPhong]);const mine=uid?await thanhVien(pool,d.maPhong,uid):null;let requests=[];if(uid===d.maTruongNhom)[requests]=await pool.query(`SELECT y.MaYeuCau AS maYeuCau,y.MaNguoiDung AS maNguoiDung,nd.HoTen AS hoTen,y.NgayTao AS ngayTao FROM YeuCauVaoDoi y JOIN NguoiDung nd ON nd.MaNguoiDung=y.MaNguoiDung WHERE y.MaDoi=? AND y.TrangThai='pending' ORDER BY y.NgayTao`,[id]);return {...boSungChoConLai(d),...tachKhuVuc(d.khuVuc),thanhVien:members,yeuCauChoDuyet:requests,trangThaiThanhVien:mine?.TrangThai||null};}
async function taoDoi(uid,d){const [a,z]=capDo(d);const name=chuoi(d.tenNhom,'Tên nhóm',120);const khuVuc=khuVucTuForm(d);const max=Number(d.soThanhVienToiDa??20);if(!Number.isInteger(max)||max<1||max>500)throw AppError.duLieuKhongHopLe('Số thành viên tối đa phải từ 1 đến 500');const mode=d.cheDoThamGia||'free';if(!['free','approval'].includes(mode))throw AppError.duLieuKhongHopLe('Chế độ tham gia không hợp lệ');return transaction(async c=>{const limit=await layCauHinh(c,'community_max_owned_teams',3);const [[count]]=await c.query("SELECT COUNT(*) AS n FROM DoiNhom WHERE MaTruongNhom=? AND TrangThai='active'",[uid]);if(count.n>=limit)throw AppError.biTrung(`Bạn chỉ được làm trưởng tối đa ${limit} nhóm đang hoạt động`);const phong=await taoPhong(c,'team',uid);const [r]=await c.query(`INSERT INTO DoiNhom (MaTruongNhom,MaPhong,TenNhom,AnhDaiDien,MoTa,KhuVuc,TrinhDoTu,TrinhDoDen,SoThanhVienToiDa,CheDoThamGia,NoiQuy) VALUES (?,?,?,?,?,?,?,?,?,?,?)`,[uid,phong,name,chuoi(d.anhDaiDien,'Ảnh đại diện',255,false),chuoi(d.moTa,'Mô tả',5000,false),khuVuc,a,z,max,mode,chuoi(d.noiQuy,'Nội quy',5000,false)]);return {maDoi:r.insertId,maPhong:phong};});}
async function capNhatDoi(uid,id,d){id=so(id,'Mã đội');return transaction(async c=>{const team=await thongTinDoi(c,id,true);if(team.maTruongNhom!==uid)throw AppError.khongDuQuyen();if(team.trangThai!=='active')throw AppError.biTrung('Nhóm không còn hoạt động','INVALID_STATE');const [a,z]=capDo({trinhDoTu:d.trinhDoTu??team.TrinhDoTu,trinhDoDen:d.trinhDoDen??team.TrinhDoDen});const max=Number(d.soThanhVienToiDa??team.SoThanhVienToiDa),n=await demThanhVien(c,team.maPhong);if(!Number.isInteger(max)||max<n||max>500)throw AppError.duLieuKhongHopLe('Số thành viên tối đa không được nhỏ hơn số hiện tại và không quá 500');const mode=d.cheDoThamGia??team.CheDoThamGia;if(!['free','approval'].includes(mode))throw AppError.duLieuKhongHopLe('Chế độ tham gia không hợp lệ');const khuVuc=khuVucCapNhat(d,team.KhuVuc);await c.query(`UPDATE DoiNhom SET TenNhom=?,AnhDaiDien=?,MoTa=?,KhuVuc=?,TrinhDoTu=?,TrinhDoDen=?,SoThanhVienToiDa=?,CheDoThamGia=?,NoiQuy=? WHERE MaDoi=?`,[chuoi(d.tenNhom??team.TenNhom,'Tên nhóm',120),d.anhDaiDien===undefined?team.AnhDaiDien:chuoi(d.anhDaiDien,'Ảnh',255,false),d.moTa===undefined?team.MoTa:chuoi(d.moTa,'Mô tả',5000,false),khuVuc,a,z,max,mode,d.noiQuy===undefined?team.NoiQuy:chuoi(d.noiQuy,'Nội quy',5000,false),id]);return {maDoi:id};});}
async function thamGiaDoi(uid,id){id=so(id,'Mã đội');return transaction(async c=>{const d=await thongTinDoi(c,id,true);if(d.trangThai!=='active')throw AppError.biTrung('Nhóm không còn hoạt động','INVALID_STATE');const tv=await thanhVien(c,d.maPhong,uid,true);if(tv?.TrangThai==='active')throw AppError.biTrung('Bạn đã là thành viên');const n=await demThanhVien(c,d.maPhong);if(n>=d.SoThanhVienToiDa)throw AppError.biTrung('Nhóm đã đủ thành viên');if(d.CheDoThamGia==='approval'){const [[pending]]=await c.query("SELECT MaYeuCau FROM YeuCauVaoDoi WHERE MaDoi=? AND MaNguoiDung=? AND TrangThai='pending'",[id,uid]);if(pending)throw AppError.biTrung('Bạn đã gửi yêu cầu và đang chờ duyệt');if(tv)await c.query("UPDATE ThanhVienPhong SET TrangThai='left',NgayRoi=NOW() WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,uid]);const [r]=await c.query("INSERT INTO YeuCauVaoDoi (MaDoi,MaNguoiDung,TrangThai) VALUES (?,?,'pending')",[id,uid]);await bao(c,d.maTruongNhom,'team_request','Có yêu cầu tham gia nhóm',`Có người gửi yêu cầu tham gia nhóm "${d.TenNhom}".`,'team',id);return {maDoi:id,maPhong:d.maPhong,trangThai:'pending',maYeuCau:r.insertId};}if(tv)await c.query("UPDATE ThanhVienPhong SET TrangThai='active',VaiTro='member',NgayVao=NOW(),NgayRoi=NULL WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,uid]);else await c.query("INSERT INTO ThanhVienPhong (MaPhong,MaNguoiDung,VaiTro,TrangThai) VALUES (?,?,'member','active')",[d.maPhong,uid]);await c.query("UPDATE YeuCauVaoDoi SET TrangThai='cancelled',NgayXuLy=NOW() WHERE MaDoi=? AND MaNguoiDung=? AND TrangThai='pending'",[id,uid]);await bao(c,d.maTruongNhom,'post_joined','Có người vào nhóm',`Một người chơi vừa tham gia nhóm "${d.TenNhom}".`,'team',id);return {maDoi:id,maPhong:d.maPhong,maTruongNhom:d.maTruongNhom,trangThai:'active'};});}
async function xuLyYeuCau(uid,id,requestId,accept){id=so(id,'Mã đội');requestId=so(requestId,'Mã yêu cầu');return transaction(async c=>{const d=await thongTinDoi(c,id,true);if(d.maTruongNhom!==uid)throw AppError.khongDuQuyen();const [[r]]=await c.query("SELECT * FROM YeuCauVaoDoi WHERE MaYeuCau=? AND MaDoi=? AND TrangThai='pending' FOR UPDATE",[requestId,id]);if(!r)throw AppError.khongTimThay('Yêu cầu không tồn tại hoặc đã được xử lý');if(accept){const n=await demThanhVien(c,d.maPhong);if(n>=d.SoThanhVienToiDa)throw AppError.biTrung('Nhóm đã đủ thành viên, không thể duyệt');const tv=await thanhVien(c,d.maPhong,r.MaNguoiDung,true);if(tv)await c.query("UPDATE ThanhVienPhong SET TrangThai='active',VaiTro='member',NgayVao=NOW(),NgayRoi=NULL WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,r.MaNguoiDung]);else await c.query("INSERT INTO ThanhVienPhong (MaPhong,MaNguoiDung,VaiTro,TrangThai) VALUES (?,?,'member','active')",[d.maPhong,r.MaNguoiDung]);}await c.query("UPDATE YeuCauVaoDoi SET TrangThai=?,NgayXuLy=NOW() WHERE MaYeuCau=?",[accept?'accepted':'rejected',requestId]);await bao(c,r.MaNguoiDung,accept?'team_accepted':'team_rejected',accept?'Yêu cầu tham gia được duyệt':'Yêu cầu tham gia bị từ chối',accept?`Bạn đã được duyệt vào nhóm "${d.TenNhom}".`:`Yêu cầu tham gia nhóm "${d.TenNhom}" đã bị từ chối.`,'team',id);return {maDoi:id,maPhong:d.maPhong,maYeuCau:requestId,maNguoiDung:r.MaNguoiDung,maTruongNhom:d.maTruongNhom,trangThai:accept?'accepted':'rejected'};});}
async function huyYeuCau(uid,id){id=so(id,'Mã đội');return transaction(async c=>{const [r]=await c.query("UPDATE YeuCauVaoDoi SET TrangThai='cancelled',NgayXuLy=NOW() WHERE MaDoi=? AND MaNguoiDung=? AND TrangThai='pending'",[id,uid]);if(!r.affectedRows)throw AppError.khongTimThay('Không có yêu cầu đang chờ');return {maDoi:id,trangThai:'cancelled'};});}
async function roiDoi(uid,id){id=so(id,'Mã đội');return transaction(async c=>{const d=await thongTinDoi(c,id,true);if(d.maTruongNhom===uid)throw AppError.khongDuQuyen('Trưởng nhóm phải chuyển quyền trước khi rời hoặc giải tán nhóm');const tv=await thanhVien(c,d.maPhong,uid,true);if(!tv||tv.TrangThai!=='active')throw AppError.khongTimThay('Bạn không phải thành viên');await c.query("UPDATE ThanhVienPhong SET TrangThai='left',NgayRoi=NOW() WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,uid]);return {maDoi:id,trangThai:'left'};});}
async function xoaThanhVienDoi(uid,id,memberId){id=so(id,'Mã đội');memberId=so(memberId,'Mã thành viên');return transaction(async c=>{const d=await thongTinDoi(c,id,true);if(d.maTruongNhom!==uid)throw AppError.khongDuQuyen();if(memberId===uid)throw AppError.duLieuKhongHopLe('Không thể tự xóa trưởng nhóm');const tv=await thanhVien(c,d.maPhong,memberId,true);if(!tv||tv.TrangThai!=='active')throw AppError.khongTimThay('Thành viên không tồn tại');await c.query("UPDATE ThanhVienPhong SET TrangThai='removed',NgayRoi=NOW() WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,memberId]);await bao(c,memberId,'member_removed','Bạn đã bị xóa khỏi nhóm',`Bạn đã bị trưởng nhóm xóa khỏi "${d.TenNhom}".`,'team',id);return {maDoi:id,maNguoiDung:memberId};});}
async function chuyenQuyen(uid,id,memberId){id=so(id,'Mã đội');memberId=so(memberId,'Mã thành viên');return transaction(async c=>{const d=await thongTinDoi(c,id,true);if(d.maTruongNhom!==uid)throw AppError.khongDuQuyen();if(uid===memberId)throw AppError.duLieuKhongHopLe('Người nhận phải là thành viên khác');const tv=await thanhVien(c,d.maPhong,memberId,true);if(!tv||tv.TrangThai!=='active'||tv.VaiTro!=='member')throw AppError.duLieuKhongHopLe('Chỉ chuyển quyền cho thành viên đang hoạt động');await c.query("UPDATE ThanhVienPhong SET VaiTro='member' WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,uid]);await c.query("UPDATE ThanhVienPhong SET VaiTro='owner' WHERE MaPhong=? AND MaNguoiDung=?",[d.maPhong,memberId]);await c.query('UPDATE DoiNhom SET MaTruongNhom=? WHERE MaDoi=?',[memberId,id]);await bao(c,memberId,'team_owner_changed','Bạn đã trở thành trưởng nhóm',`Bạn đã được chuyển quyền trưởng nhóm "${d.TenNhom}".`,'team',id);await bao(c,uid,'team_owner_changed','Bạn đã chuyển quyền trưởng nhóm',`Bạn đã chuyển quyền trưởng nhóm "${d.TenNhom}".`,'team',id);return {maDoi:id,maTruongNhom:memberId};});}
async function giaiTan(uid, id, lyDo) {
  id = so(id, 'Mã đội');
  const ly = lyDoDong(lyDo);
  return transaction(async (c) => {
    const d = await thongTinDoi(c, id, true);
    if (d.maTruongNhom !== uid) throw AppError.khongDuQuyen();
    if (d.trangThai !== 'active') throw AppError.biTrung('Nhóm không còn hoạt động', 'INVALID_STATE');
    await c.query("UPDATE DoiNhom SET TrangThai='disbanded',LyDoDong=? WHERE MaDoi=?", [ly, id]);
    await c.query("UPDATE PhongChat SET TrangThai='readonly' WHERE MaPhong=?", [d.maPhong]);
    await c.query('DELETE FROM TinNhan WHERE MaPhong=?', [d.maPhong]);
    const [members] = await c.query("SELECT MaNguoiDung FROM ThanhVienPhong WHERE MaPhong=? AND TrangThai='active' AND MaNguoiDung<>?", [d.maPhong, uid]);
    const noiDung = ly === 'du_nguoi' ? `Nhóm "${d.TenNhom}" đã đủ người và được trưởng nhóm đóng.` : `Nhóm "${d.TenNhom}" đã được trưởng nhóm giải tán.`;
    for (const m of members) await bao(c, m.MaNguoiDung, 'team_disbanded', 'Nhóm đã giải tán', noiDung, 'team', id);
    return { maDoi: id, trangThai: 'disbanded', lyDo: ly, maPhong: d.maPhong };
  });
}

async function cuaToiDoi(uid){const [rows]=await pool.query(`SELECT d.MaDoi AS maDoi,d.TenNhom AS tenNhom,d.TrangThai AS trangThai,d.AnhDaiDien AS anhDaiDien,d.KhuVuc AS khuVuc,d.TrinhDoTu AS trinhDoTu,d.TrinhDoDen AS trinhDoDen,d.SoThanhVienToiDa AS soThanhVienToiDa,(SELECT COUNT(*) FROM ThanhVienPhong t2 WHERE t2.MaPhong=d.MaPhong AND t2.TrangThai='active') AS soThanhVien,d.MaPhong AS maPhong,tv.VaiTro AS vaiTro,tv.TrangThai AS trangThaiThanhVien FROM DoiNhom d JOIN ThanhVienPhong tv ON tv.MaPhong=d.MaPhong AND tv.MaNguoiDung=? WHERE d.TrangThai NOT IN ('removed','hidden') AND tv.TrangThai IN ('active','left') ORDER BY d.NgayTao DESC`,[uid]);return {doiNhom:rows.map((r)=>({...r,...tachKhuVuc(r.khuVuc)}))};}

// Job G8.3: kết thúc bài đã qua giờ kết thúc theo đồng hồ MySQL.
async function ketThucBaiHetHan(){return transaction(async c=>{const [rows]=await c.query(`SELECT MaBai,MaPhong,MaNguoiTao,TieuDe FROM BaiTimNguoi WHERE TrangThai IN ('open','full','closed') AND TIMESTAMP(NgayChoi,GioKetThuc)<=NOW() FOR UPDATE`);for(const b of rows){await c.query("UPDATE BaiTimNguoi SET TrangThai='ended' WHERE MaBai=?",[b.MaBai]);await c.query("UPDATE PhongChat SET TrangThai='readonly' WHERE MaPhong=?",[b.MaPhong]);const [members]=await c.query("SELECT MaNguoiDung FROM ThanhVienPhong WHERE MaPhong=? AND TrangThai='active'",[b.MaPhong]);for(const m of members)if(m.MaNguoiDung!==b.MaNguoiTao)await bao(c,m.MaNguoiDung,'post_ended','Buổi tìm người đã kết thúc',`Bài "${b.TieuDe}" đã kết thúc.`,'player_post',b.MaBai);}return rows.map(x=>({maBai:x.MaBai,maPhong:x.MaPhong}));});}

module.exports={donDatSanChoBai,timCoSoChoBai,cacSanCuaCoSo,lietKeBai,layBai,taoBai,thamGiaBai,roiBai,suaBai,dongMoBai,huyBai,xoaThanhVienBai,cuaToiBai,lietKeDoi,layDoi,taoDoi,capNhatDoi,thamGiaDoi,xuLyYeuCau,huyYeuCau,roiDoi,xoaThanhVienDoi,chuyenQuyen,giaiTan,cuaToiDoi,ketThucBaiHetHan};
