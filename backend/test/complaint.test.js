const test = require('node:test');
const assert = require('node:assert/strict');
const kiemTraAdmin = require('../src/validators/admin');
const kiemTraKhach = require('../src/validators/customer');

test('Khách khiếu nại: nội dung 10–1000 ký tự', () => {
  const luocDo = kiemTraKhach.guiKhieuNai.body;
  assert.equal(luocDo.safeParse({ noiDung: 'ngắn' }).success, false);
  assert.equal(luocDo.safeParse({ noiDung: 'Chủ sân không hoàn tiền cho tôi' }).success, true);
  assert.equal(luocDo.safeParse({ noiDung: 'a'.repeat(1001) }).success, false);
  assert.equal(luocDo.safeParse({ noiDung: 'Chủ sân không hoàn tiền', giaiDoan: 'khac' }).success, false);
});

test('Admin xử lý khiếu nại: bác bỏ phải có lý do', () => {
  const luocDo = kiemTraAdmin.xuLyKhieuNai.body;
  assert.equal(luocDo.safeParse({ quyetDinh: 'upheld' }).success, true);
  assert.equal(luocDo.safeParse({ quyetDinh: 'rejected' }).success, false);
  assert.equal(luocDo.safeParse({ quyetDinh: 'rejected', ghiChu: 'Không có bằng chứng' }).success, true);
  assert.equal(luocDo.safeParse({ quyetDinh: 'ban' }).success, false);
});

test('G14 khiếu nại: bắt buộc chọn lý do (phanLoai), mô tả không bắt buộc', () => {
  const luocDo = kiemTraKhach.guiKhieuNai.body;
  for (const phanLoai of ['cham_duyet', 'chua_hoan_tien', 'tu_choi_thanh_toan', 'tu_choi_hoan_tien']) {
    assert.equal(luocDo.safeParse({ phanLoai }).success, true, phanLoai);
  }
  assert.equal(luocDo.safeParse({}).success, false); // không chọn lý do
  assert.equal(luocDo.safeParse({ phanLoai: 'khong_co' }).success, false);
  assert.equal(luocDo.safeParse({ phanLoai: 'khac' }).success, false); // lý do khác: bắt buộc mô tả
  assert.equal(luocDo.safeParse({ phanLoai: 'khac', moTa: 'abc' }).success, false);
  assert.equal(luocDo.safeParse({ phanLoai: 'khac', moTa: 'Sân bẩn' }).success, true);
  assert.equal(luocDo.safeParse({ phanLoai: 'khac', moTa: 'a'.repeat(701) }).success, false);
});

test('G14 khiếu nại: bốn lý do chính + Khác, nhãn đúng yêu cầu', () => {
  const { PHAN_LOAI, DANH_SACH_PHAN_LOAI } = require('../src/services/complaintService');
  assert.deepEqual(DANH_SACH_PHAN_LOAI, ['cham_duyet', 'chua_hoan_tien', 'tu_choi_thanh_toan', 'tu_choi_hoan_tien', 'khac']);
  assert.equal(PHAN_LOAI.cham_duyet.nhan, 'Chủ sân chậm duyệt');
  assert.equal(PHAN_LOAI.chua_hoan_tien.nhan, 'Chủ sân chưa hoàn tiền');
  assert.equal(PHAN_LOAI.tu_choi_thanh_toan.nhan, 'Chủ sân từ chối đơn đã thanh toán');
  assert.equal(PHAN_LOAI.tu_choi_hoan_tien.nhan, 'Chủ sân từ chối hoàn tiền');
  assert.equal(PHAN_LOAI.khac.nhan, 'Lý do khác');
});
