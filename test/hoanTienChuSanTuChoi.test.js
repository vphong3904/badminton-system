const test = require('node:test');
const assert = require('node:assert/strict');

// Mục Hoàn tiền của chủ sân (G11.J12 / UC-15): nút "Từ chối hoàn tiền" CHỈ cho khoản hoàn của đơn tự hủy do quá hạn duyệt;
// mọi loại hoàn đều kèm ảnh chuyển khoản khách gửi để chủ sân xem.
let cacDong = [];
const ketNoiGia = { async query() { return [cacDong]; } };
const dbPath = require.resolve('../src/config/db');
require.cache[dbPath] = {
  id: dbPath, filename: dbPath, loaded: true,
  exports: { pool: ketNoiGia, thucHienGiaoDich: async (ham) => ham(ketNoiGia) },
};
const dichVu = require('../src/services/ownerBookingService');
const fetchThat = global.fetch;

const dongMau = (rieng = {}) => ({
  maHoanTien: 1, maThanhToan: 55, maDatSan: 10, maDon: 'BK001', soTienHoan: 150000, soTienDaTra: 150000,
  trangThaiHoanTien: 'processing', loai: 'owner_cancel', quaHan: 0,
  trangThaiDon: 'cancelled', nguoiHuy: 'system', lyDoHuy: 'Qua han duyet',
  anhChuyenKhoanKhachUrl: '/tep-tai-len/1-abc.png', ...rieng,
});

test('Đơn tự hủy quá hạn duyệt + khoản hoàn processing → coTheTuChoi = true, có ảnh khách chuyển khoản', async () => {
  cacDong = [dongMau()];
  const [r] = await dichVu.lietKeHoanTien(3, 'processing');
  assert.equal(r.donQuaHanDuyet, true);
  assert.equal(r.coTheTuChoi, true);
  assert.equal(r.anhChuyenKhoanKhachUrl, '/tep-tai-len/1-abc.png');
});

test('Khoản hoàn waiting_info của đơn quá hạn duyệt vẫn được từ chối (khớp hoanTienService)', async () => {
  cacDong = [dongMau({ trangThaiHoanTien: 'waiting_info' })];
  const [r] = await dichVu.lietKeHoanTien(3, 'processing');
  assert.equal(r.coTheTuChoi, true);
});

test('Các loại hoàn khác (khách huỷ, chủ sân huỷ) KHÔNG có nút từ chối nhưng vẫn có ảnh chuyển khoản', async () => {
  cacDong = [
    dongMau({ maHoanTien: 2, loai: 'cancel', nguoiHuy: 'customer', lyDoHuy: null }),
    dongMau({ maHoanTien: 3, loai: 'owner_cancel', nguoiHuy: 'owner', lyDoHuy: 'Dong san bao tri' }),
    dongMau({ maHoanTien: 4, nguoiHuy: 'admin', lyDoHuy: 'Qua han duyet' }), // chỉ system mới tính
  ];
  const kq = await dichVu.lietKeHoanTien(3, 'processing');
  for (const r of kq) {
    assert.equal(r.coTheTuChoi, false, `hoàn #${r.maHoanTien}`);
    assert.equal(r.donQuaHanDuyet, false);
    assert.equal(r.anhChuyenKhoanKhachUrl, '/tep-tai-len/1-abc.png');
  }
});

test('Khoản hoàn đã chuyển (refunded) của đơn quá hạn duyệt → không còn từ chối được', async () => {
  cacDong = [dongMau({ trangThaiHoanTien: 'refunded' })];
  const [r] = await dichVu.lietKeHoanTien(3, 'refunded');
  assert.equal(r.donQuaHanDuyet, true);
  assert.equal(r.coTheTuChoi, false);
});

// Nút "Tải ảnh QR về máy": backend dựng PNG QR từ chuỗi VietQR (img.vietqr.io bị trình duyệt chặn CORS nên web không tự tải được).
test('layAnhQrHoanTien: khách đã nhập TK, máy chủ không ra được internet → trả QR trơn PNG dựng tại backend', async () => {
  global.fetch = async () => { throw new Error('offline'); };
  cacDong = [{ soTien: 150000, maDon: 'BK001', tenNganHang: 'Vietcombank', maNganHang: 'VCB', soTaiKhoan: '0123456789', chuTaiKhoan: 'NGUYEN VAN A' }];
  const anh = await dichVu.layAnhQrHoanTien(3, 1);
  assert.ok(Buffer.isBuffer(anh));
  assert.deepEqual([...anh.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]); // chữ ký PNG
  global.fetch = fetchThat;
});

test('layAnhQrHoanTien: khoản hoàn không thuộc cơ sở của chủ sân → 404', async () => {
  cacDong = [];
  ketNoiGia.query = async () => [[undefined]];
  await assert.rejects(() => dichVu.layAnhQrHoanTien(3, 999), (loi) => loi.statusCode === 404 || loi.status === 404 || /Không tìm thấy/.test(loi.message));
});

test('layAnhQrHoanTien: ưu tiên ảnh VietQR chính thức (img.vietqr.io); lỗi mạng → QR trơn', async () => {
  const fetchGoc = global.fetch;
  const hang = { soTien: 150000, maDon: 'BK001', tenNganHang: 'Vietcombank', maNganHang: 'VCB', soTaiKhoan: '0123456789', chuTaiKhoan: 'NGUYEN VAN A' };
  ketNoiGia.query = async () => [[hang]];
  try {
    const anhVietQr = Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2, 3, 4, 5]);
    let urlGoi = '';
    global.fetch = async (url) => { urlGoi = String(url); return { ok: true, headers: { get: () => 'image/png' }, arrayBuffer: async () => anhVietQr }; };
    const a = await dichVu.layAnhQrHoanTien(3, 1);
    assert.match(urlGoi, /^https:\/\/img\.vietqr\.io\/image\/VCB-0123456789-compact2\.png\?/);
    assert.match(urlGoi, /amount=150000/);
    assert.deepEqual(a, anhVietQr);

    global.fetch = async () => { throw new Error('offline'); };
    const b = await dichVu.layAnhQrHoanTien(3, 1);
    assert.notDeepEqual(b, anhVietQr);
    assert.deepEqual([...b.subarray(0, 4)], [0x89, 0x50, 0x4e, 0x47]); // vẫn là PNG hợp lệ
  } finally { global.fetch = fetchGoc; }
});
