const { z } = require('zod');
const quyTac = require('./quyTac');

const ngay = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine((giaTri) => {
  const ngayDate = new Date(`${giaTri}T00:00:00Z`);
  return !Number.isNaN(ngayDate.getTime()) && ngayDate.toISOString().slice(0, 10) === giaTri;
});
const boLocNgay = z.object({
  tuNgay: ngay.optional(),
  denNgay: ngay.optional(),
}).refine((duLieu) => !duLieu.tuNgay || !duLieu.denNgay || duLieu.tuNgay <= duLieu.denNgay, {
  message: 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc',
  path: ['denNgay'],
});

// Doanh thu: lọc theo năm (nam), tháng (nam + thang), hoặc khoảng ngày tự chọn (tuNgay/denNgay).
// Nếu có tuNgay/denNgay thì ưu tiên hơn nam/thang. maCoSo: chỉ tính 1 cơ sở.
exports.doanhThu = {
  query: z.object({
    nam: z.coerce.number().int().min(2000).max(2100).optional(),
    thang: z.coerce.number().int().min(1).max(12).optional(),
    tuNgay: ngay.optional(),
    denNgay: ngay.optional(),
    maCoSo: z.coerce.number().int().positive().optional(),
  }).refine((duLieu) => !duLieu.tuNgay || !duLieu.denNgay || duLieu.tuNgay <= duLieu.denNgay, {
    message: 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc',
    path: ['denNgay'],
  }).refine((duLieu) => !duLieu.thang || duLieu.nam, {
    message: 'Lọc theo tháng cần truyền thêm nam',
    path: ['thang'],
  }),
};
exports.congNo = { query: z.object({ maCoSo: z.coerce.number().int().positive().optional() }) };
exports.topKhach = { query: boLocNgay };
exports.topSan = { query: boLocNgay };

// ----- Đơn đặt sân (chủ sân xem) -----
const maSo = z.coerce.number().int().positive();
exports.danhSachDon = {
  query: z.object({
    trangThai: z.enum(['pending_payment', 'confirmed', 'checked_in', 'completed', 'cancelled', 'expired']).optional(),
    trangThaiThanhToan: z.enum(['pending', 'confirming', 'success', 'failed', 'expired', 'late_payment']).optional(),
    maCoSo: maSo.optional(),
    maSan: maSo.optional(),
    ngay: ngay.optional(), // đúng 1 ngày chơi; ưu tiên hơn tuNgay/denNgay
    tuNgay: ngay.optional(),
    denNgay: ngay.optional(),
    soDong: z.coerce.number().int().min(1).max(200).optional(),
    tuKhoa: z.string().trim().min(1).max(50).optional(),
    trang: maSo.optional(),
    sapXep: z.enum(['moi-nhat', 'cu-nhat', 'han-xac-nhan', 'thanh-toan-moi-nhat', 'thanh-toan-cu-nhat']).optional(), // mặc định moi-nhat: ngày chơi mới nhất trước; han-xac-nhan: hàng đợi duyệt thanh toán (G2); thanh-toan-*: theo giờ thu tiền (G9.A2)
  }).refine((duLieu) => !duLieu.tuNgay || !duLieu.denNgay || duLieu.tuNgay <= duLieu.denNgay, {
    message: 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc',
    path: ['denNgay'],
  }),
};
exports.maDon = { params: z.object({ maDatSan: maSo }) };
exports.tuChoiThanhToan = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    lyDo: z.string().trim().min(2, 'Vui lòng nhập lý do từ chối.').max(255, 'Lý do tối đa 255 ký tự.'),
  }),
};
exports.huyDon = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    lyDo: z.string({ error: 'Vui lòng nhập lý do huỷ đơn.' }).trim()
      .min(2, 'Vui lòng nhập lý do huỷ đơn.').max(255, 'Lý do tối đa 255 ký tự.'),
    // G9.D1: huỷ MỘT PHẦN — mã các buổi (DatSan) cần huỷ, cùng đợt thanh toán với đơn trên URL. Không gửi = huỷ như cũ.
    // Số tiền hoàn do máy chủ tính (100% TongTien các buổi chọn), chủ sân không nhập.
    cacBuoi: z.array(maSo, { error: 'cacBuoi phải là danh sách mã buổi.' })
      .min(1, 'Chọn ít nhất 1 buổi cần huỷ.').max(100, 'Mỗi lần chỉ huỷ tối đa 100 buổi.')
      .refine((ds) => new Set(ds.map(Number)).size === ds.length, 'Danh sách buổi bị trùng mã.')
      .optional(),
  }),
};

// ----- Đơn chủ sân tự tạo: đánh dấu đã thu / huỷ (không hoàn tiền) -----
const coTatCaBuoi = z.enum(['true', 'false']).transform((giaTri) => giaTri === 'true').optional();
exports.daThuDon = {
  params: z.object({ maDatSan: maSo }),
  query: z.object({ tatCaBuoi: coTatCaBuoi }), // true: đánh dấu cả lịch cố định (cùng MaLichCoDinh)
  body: z.object({}),
};
exports.huyDonOwner = {
  params: z.object({ maDatSan: maSo }),
  query: z.object({ tatCaBuoi: coTatCaBuoi }), // true: huỷ mọi buổi chưa chơi của lịch cố định
  body: z.object({
    lyDo: z.string().trim().min(2, 'Lý do phải từ 2 ký tự.').max(255, 'Lý do tối đa 255 ký tự.').optional(),
  }),
};

// ----- Hoàn tiền (chủ sân) -----
exports.danhSachHoanTien = {
  query: z.object({ trangThai: z.enum(['processing', 'refunded']).optional() }), // processing = chờ hoàn (gồm not_received/escalated); refunded = đã hoàn (gồm received)
};
// G4: chứng từ hoàn = ảnh (multipart, field `anhChungTu`), bắt buộc; không còn mã giao dịch.
exports.hoanThanhHoanTien = { params: z.object({ maThanhToan: maSo }) };
// G11.J12: chủ sân từ chối hoàn khoản của đơn tự hủy quá hạn duyệt; lý do bắt buộc 10–500 ký tự.
exports.anhQrHoanTien = { params: z.object({ maHoanTien: maSo }) };
exports.tuChoiHoanTien = {
  params: z.object({ maHoanTien: maSo }),
  body: z.object({ lyDo: z.string({ required_error: 'Vui lòng nhập lý do từ chối hoàn tiền.' }).trim()
    .min(10, 'Lý do từ chối phải có ít nhất 10 ký tự.').max(500, 'Lý do từ chối tối đa 500 ký tự.') }),
};

// ----- Chủ sân tạo đơn (khách tại chỗ / cố định) -----
const gio = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Giờ phải dạng HH:MM')
  .refine((giaTri) => /:(00|30)$/.test(giaTri), 'Giờ phải theo mốc 30 phút (HH:00 hoặc HH:30).');
exports.taoDon = {
  body: z.object({
    maSan: z.number().int().positive(),
    ngay,
    ngayKetThuc: ngay.optional(), // có → khách cố định, mỗi ngày trong khoảng ngay..ngayKetThuc
    gioBatDau: gio,
    gioKetThuc: gio,
    tenKhach: quyTac.tenKhachDat,
    soDienThoai: quyTac.soDienThoaiLienHe,
    ghiChu: quyTac.ghiChu.optional(),
    daThu: z.boolean().optional(), // khách đã trả tiền chưa (mặc định: chưa thu)
  }).refine((duLieu) => duLieu.gioKetThuc > duLieu.gioBatDau, {
    message: 'Giờ kết thúc phải sau giờ bắt đầu',
    path: ['gioKetThuc'],
  }).refine((duLieu) => !duLieu.ngayKetThuc || duLieu.ngayKetThuc >= duLieu.ngay, {
    message: 'Ngày kết thúc phải sau hoặc bằng ngày bắt đầu',
    path: ['ngayKetThuc'],
  }),
};

// ----- Thống kê khách hàng đặt sân (chủ sân) -----
const kiemTraKhoangNgay = [
  (duLieu) => !duLieu.tuNgay || !duLieu.denNgay || duLieu.tuNgay <= duLieu.denNgay,
  { message: 'Ngày bắt đầu phải trước hoặc bằng ngày kết thúc', path: ['denNgay'] },
];
const trangVaSoDong = {
  trang: maSo.optional(),
  soDong: z.coerce.number().int().min(1).max(100).optional(),
};
exports.thongKeKhach = {
  query: z.object({ tuNgay: ngay.optional(), denNgay: ngay.optional(), maCoSo: maSo.optional() })
    .refine(...kiemTraKhoangNgay),
};
exports.danhSachKhach = {
  query: z.object({
    tuNgay: ngay.optional(),
    denNgay: ngay.optional(),
    maCoSo: maSo.optional(),
    tuKhoa: z.string().trim().min(1).max(50).optional(),
    nhom: z.enum(['moi', 'quay-lai']).optional(), // moi: khách đặt lần đầu trong khoảng; quay-lai: từ 2 lượt trở lên
    sapXep: z.enum(['luot-dat', 'chi-tieu', 'gan-nhat', 'ten']).optional(),
    ...trangVaSoDong,
  }).refine(...kiemTraKhoangNgay),
};
exports.chiTietKhach = {
  query: z.object({
    maKhachHang: maSo.optional(),
    soDienThoai: z.string().trim().min(6).max(20).optional(),
    maCoSo: maSo.optional(),
    tuNgay: ngay.optional(),
    denNgay: ngay.optional(),
    ...trangVaSoDong,
  }).refine(...kiemTraKhoangNgay)
    .refine((duLieu) => Boolean(duLieu.maKhachHang) !== Boolean(duLieu.soDienThoai), {
      message: 'Truyền đúng một trong hai: maKhachHang hoặc soDienThoai',
      path: ['maKhachHang'],
    }),
};
