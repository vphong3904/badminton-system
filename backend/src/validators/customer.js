const { z } = require('zod');
const quyTac = require('./quyTac');

const ngay = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày phải dạng YYYY-MM-DD')
  .refine((giaTri) => {
    const ngayDate = new Date(`${giaTri}T00:00:00Z`);
    return !Number.isNaN(ngayDate.getTime()) && ngayDate.toISOString().slice(0, 10) === giaTri;
  }, 'Ngày không hợp lệ');
const gio = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Giờ phải dạng HH:MM')
  .refine((giaTri) => /:(00|30)$/.test(giaTri), 'Giờ phải theo mốc 30 phút (HH:00 hoặc HH:30).');
// Riêng tìm cơ sở theo khung giờ: nhận phút bất kỳ (00–59); BE tự mở rộng ra mốc 30 phút bao trùm khoảng giờ.
const gioTuDo = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Giờ phải dạng HH:MM');
const maSo = z.coerce.number().int().positive();

const khungGio = {
  ngay,
  gioBatDau: gio,
  gioKetThuc: gio,
};

// Tìm cơ sở: mọi tiêu chí tuỳ chọn, nếu chọn nhiều thì kết hợp (AND).
const soTuyChon = (thongBao) => z.coerce.number({ error: thongBao });
exports.timCoSo = {
  query: z.object({
    // Ngày + giờ bắt đầu + giờ kết thúc đi chung: có 1 thì phải có đủ 3.
    ngay: ngay.optional(),
    gioBatDau: gioTuDo.optional(),
    gioKetThuc: gioTuDo.optional(),
    tinhThanh: z.string().trim().min(2).max(80).optional(),
    quanHuyen: z.string().trim().min(2).max(80).optional(),
    // Khoảng giá/giờ (VNĐ): nhập cả tối thiểu lẫn tối đa.
    giaToiThieu: soTuyChon('Giá tối thiểu phải là số.')
      .int('Giá tối thiểu phải là số nguyên.').min(0, 'Giá tối thiểu không được âm.').optional(),
    giaToiDa: soTuyChon('Giá tối đa phải là số.')
      .int('Giá tối đa phải là số nguyên.').min(0, 'Giá tối đa không được âm.').optional(),
    // GPS của khách (tuỳ chọn): có thì xếp gần → xa, không có thì xếp theo sao.
    viDo: soTuyChon('Vĩ độ không hợp lệ.').min(-90).max(90).optional(),
    kinhDo: soTuyChon('Kinh độ không hợp lệ.').min(-180).max(180).optional(),
  }).superRefine((d, ctx) => {
    const loi = (path, message) => ctx.addIssue({ code: 'custom', path: [path], message });
    const coKhung = [d.ngay, d.gioBatDau, d.gioKetThuc];
    if (coKhung.some(Boolean) && !coKhung.every(Boolean)) {
      if (!d.ngay) loi('ngay', 'Vui lòng chọn ngày.');
      if (!d.gioBatDau) loi('gioBatDau', 'Vui lòng chọn giờ bắt đầu.');
      if (!d.gioKetThuc) loi('gioKetThuc', 'Vui lòng chọn giờ kết thúc.');
    }
    if (d.gioBatDau && d.gioKetThuc && d.gioKetThuc <= d.gioBatDau) {
      loi('gioKetThuc', 'Giờ kết thúc phải sau giờ bắt đầu');
    }
    if (d.quanHuyen && !d.tinhThanh) loi('tinhThanh', 'Vui lòng chọn Tỉnh/Thành phố trước.');
    if ((d.giaToiThieu === undefined) !== (d.giaToiDa === undefined)) {
      if (d.giaToiThieu === undefined) loi('giaToiThieu', 'Vui lòng nhập giá tối thiểu.');
      else loi('giaToiDa', 'Vui lòng nhập giá tối đa.');
    } else if (d.giaToiThieu !== undefined && d.giaToiDa < d.giaToiThieu) {
      loi('giaToiDa', 'Giá tối đa phải lớn hơn hoặc bằng giá tối thiểu.');
    }
    if ((d.viDo === undefined) !== (d.kinhDo === undefined)) {
      loi(d.viDo === undefined ? 'viDo' : 'kinhDo', 'Cần gửi đủ vĩ độ và kinh độ.');
    }
  }),
};

exports.maCoSo = { params: z.object({ maCoSo: maSo }) };
exports.themYeuThich = { body: z.object({ maCoSo: maSo }) };
exports.maSan = { params: z.object({ maSan: maSo }) };
exports.lichNgay = {
  params: z.object({ maCoSo: maSo }),
  query: z.object({ ngay }),
};
exports.kiemTraTrong = {
  params: z.object({ maSan: maSo }),
  query: z.object(khungGio).refine((duLieu) => duLieu.gioKetThuc > duLieu.gioBatDau, {
    message: 'Giờ kết thúc phải sau giờ bắt đầu',
    path: ['gioKetThuc'],
  }),
};

const thongTinDat = z.object({
  maSan: z.number().int().positive(),
  ngay: ngay,
  gioBatDau: gio,
  gioKetThuc: gio,
  // FE luôn gửi đủ tên + SĐT liên hệ (booking_confirm_screen) nên BE bắt buộc, không tự lấy hồ sơ nữa.
  tenKhach: quyTac.tenKhachDat,
  soDienThoai: quyTac.soDienThoaiLienHe,
  ghiChu: quyTac.ghiChu.optional(),
}).refine((duLieu) => duLieu.gioKetThuc > duLieu.gioBatDau, {
  message: 'Giờ kết thúc phải sau giờ bắt đầu',
  path: ['gioKetThuc'],
});

exports.datLe = { body: thongTinDat };
exports.datCoDinh = {
  body: thongTinDat.extend({ ngayKetThuc: ngay }).refine((duLieu) => duLieu.ngayKetThuc >= duLieu.ngay, {
    message: 'Ngày kết thúc phải từ ngày bắt đầu trở đi',
    path: ['ngayKetThuc'],
  }),
};
exports.maDatSan = { params: z.object({ maDatSan: maSo }) };

// G11.D3: bộ lọc Lịch đặt (NGHIEP_VU_G11 §5). Không gửi `loc` = tat_ca; giá trị lạ → 400.
const CAC_LOC_DAT_SAN = ['tat_ca', 'sap_dien_ra', 'cho_thanh_toan', 'cho_duyet', 'da_xac_nhan', 'da_hoan_thanh', 'cho_hoan_tien', 'da_huy'];
exports.CAC_LOC_DAT_SAN = CAC_LOC_DAT_SAN;
exports.lietKeDatSan = {
  query: z.object({
    loc: z.enum(CAC_LOC_DAT_SAN, { error: `Bộ lọc không hợp lệ. Chỉ nhận: ${CAC_LOC_DAT_SAN.join(', ')}.` }).default('tat_ca'),
  }),
};

// Đặt nhiều sân / nhiều khung giờ trong MỘT cơ sở, MỘT ngày (DAT_NHIEU_SAN_NHIEU_KHUNG_GIO.md mục 4).
// Không giới hạn số mục (quyết định C); kích thước body đã bị chặn bởi express.json.
// Thông tin liên hệ kiểm giống đặt lẻ để FE dùng chung một bộ câu chữ lỗi (05-validation.md).
const mucChon = z.object({
  maSan: z.number({ error: 'Mã sân không hợp lệ.' }).int('Mã sân không hợp lệ.').positive('Mã sân không hợp lệ.'),
  gioBatDau: gio,
  gioKetThuc: gio,
}).refine((duLieu) => duLieu.gioKetThuc > duLieu.gioBatDau, {
  message: 'Giờ kết thúc phải sau giờ bắt đầu',
  path: ['gioKetThuc'],
});

exports.datNhieu = {
  body: z.object({
    maCoSo: z.number({ error: 'Mã cơ sở không hợp lệ.' }).int('Mã cơ sở không hợp lệ.').positive('Mã cơ sở không hợp lệ.'),
    ngay,
    tenKhach: quyTac.tenKhachDat,
    soDienThoai: quyTac.soDienThoaiLienHe,
    ghiChu: quyTac.ghiChu.optional(),
    cacMuc: z.array(mucChon, { error: 'Vui lòng chọn ít nhất một khung giờ.' })
      .min(1, 'Vui lòng chọn ít nhất một khung giờ.'),
  }),
};


// Xem đánh giá của cơ sở (công khai): phân trang `?trang&soLuong`.
exports.danhSachDanhGia = {
  params: z.object({ maCoSo: maSo }),
  query: z.object({
    trang: z.coerce.number({ error: 'Trang phải là số nguyên từ 1.' })
      .int('Trang phải là số nguyên từ 1.').min(1, 'Trang phải là số nguyên từ 1.').default(1),
    soLuong: z.coerce.number({ error: 'Số lượng phải từ 1 đến 50.' })
      .int('Số lượng phải từ 1 đến 50.')
      .min(1, 'Số lượng phải từ 1 đến 50.').max(50, 'Số lượng phải từ 1 đến 50.').default(20),
  }),
};
// Gửi đánh giá sau khi chơi. Câu chữ lỗi trùng review_sheet.dart (05-validation.md).
exports.guiDanhGia = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    soSao: z.number({ error: 'Vui lòng chọn số sao.' })
      .int('Vui lòng chọn số sao.')
      .min(1, 'Vui lòng chọn số sao.')
      .max(5, 'Số sao tối đa là 5.'),
    noiDung: z.string({ error: 'Bình luận không hợp lệ.' }).trim()
      .max(1000, 'Bình luận tối đa 1000 ký tự.').optional(),
  }),
};
// Huỷ đơn: có tiền hoàn thì body PHẢI có taiKhoanHoan (BE kiểm tra lại theo số tiền hoàn thật).
exports.huyDatSan = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    taiKhoanHoan: z.object({
      maNganHang: z.string({ error: 'Vui lòng chọn ngân hàng.' }).trim().min(2, 'Vui lòng chọn ngân hàng.').max(20),
      soTaiKhoan: z.string({ error: 'Số tài khoản chỉ gồm 6–30 chữ số.' })
        .transform((giaTri) => giaTri.replace(/[\s-]/g, ''))
        .pipe(z.string().regex(/^\d{6,30}$/, 'Số tài khoản chỉ gồm 6–30 chữ số.')),
      chuTaiKhoan: z.string({ error: 'Vui lòng nhập tên chủ tài khoản.' }).trim()
        .min(2, 'Vui lòng nhập tên chủ tài khoản.').max(100, 'Tên chủ tài khoản tối đa 100 ký tự.'),
    }).optional(),
  }).default({}),
};
// Khiếu nại hoàn tiền (app cũ gọi trực tiếp theo maHoanTien): khoản đã quá hạn hoàn, bị chủ sân từ chối, hoặc chủ sân báo đã hoàn mà khách chưa nhận (G17.E).
exports.khieuNaiHoanTien = {
  params: z.object({ maHoanTien: maSo }),
  body: z.object({
    lyDo: z.string({ error: 'Vui lòng nhập lý do khiếu nại.' }).trim()
      .min(10, 'Lý do khiếu nại tối thiểu 10 ký tự.').max(800, 'Lý do khiếu nại tối đa 800 ký tự.'),
  }),
};
exports.thongTinHoanTien = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    tenNganHang: z.string({ error: 'Vui lòng chọn ngân hàng.' }).trim()
      .min(2, 'Vui lòng chọn ngân hàng.').max(100, 'Tên ngân hàng tối đa 100 ký tự.'),
    maNganHang: z.string().trim().min(2).max(20),
    // Bỏ dấu cách/gạch trước khi kiểm (đúng chuẩn hoá FE ở 05-validation.md).
    soTaiKhoan: z.string({ error: 'Số tài khoản chỉ gồm 6–30 chữ số.' })
      .transform((giaTri) => giaTri.replace(/[\s-]/g, ''))
      .pipe(z.string().regex(/^\d{6,30}$/, 'Số tài khoản chỉ gồm 6–30 chữ số.')),
    chuTaiKhoan: z.string({ error: 'Vui lòng nhập tên chủ tài khoản.' }).trim()
      .min(2, 'Vui lòng nhập tên chủ tài khoản.').max(100, 'Tên chủ tài khoản tối đa 100 ký tự.'),
  }),
};

// Khiếu nại (mọi đơn đặt qua app) — form khiếu nại DUY NHẤT của app.
// G14: khách BẮT BUỘC chọn `phanLoai` (lý do); `moTa` là mô tả thêm (tùy chọn), RIÊNG `phanLoai='khac'` BẮT BUỘC `moTa` ≥ 5 ký tự.
// `noiDung` giữ lại cho app cũ (chưa có phanLoai): 10–1000 ký tự.
// G17.E: 6 lý do (thêm da_hoan_chua_nhan = "Chưa nhận được tiền hoàn"); nhãn tiếng Việt xem complaintService.PHAN_LOAI.
const PHAN_LOAI_KHIEU_NAI = ['cham_duyet', 'tu_choi_hoan_tien', 'da_hoan_chua_nhan', 'tu_choi_thanh_toan', 'chua_hoan_tien', 'khac'];
exports.guiKhieuNai = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    phanLoai: z.enum(PHAN_LOAI_KHIEU_NAI, { error: 'Vui lòng chọn lý do khiếu nại.' }).optional(),
    moTa: z.string().trim().max(700, 'Mô tả tối đa 700 ký tự.').optional(),
    noiDung: z.string({ error: 'Vui lòng nhập nội dung khiếu nại.' }).trim()
      .min(10, 'Nội dung khiếu nại tối thiểu 10 ký tự.')
      .max(1000, 'Nội dung khiếu nại tối đa 1000 ký tự.').optional(),
    // 'at_cancel': bấm ngay sau khi huỷ; còn lại BE tự suy ra từ trạng thái đơn.
    giaiDoan: z.enum(['at_cancel', 'after_cancel']).optional(),
  }).refine((duLieu) => duLieu.phanLoai !== undefined || duLieu.noiDung !== undefined, {
    message: 'Vui lòng chọn lý do khiếu nại.',
    path: ['phanLoai'],
  }).superRefine((duLieu, ctx) => {
    // "Lý do khác" bắt buộc có mô tả ≥ 5 ký tự (các lý do còn lại: mô tả tùy chọn).
    if (duLieu.phanLoai === 'khac' && (duLieu.moTa || '').length < 5) {
      ctx.addIssue({ code: 'custom', path: ['moTa'], message: 'Vui lòng nhập mô tả cho lý do khác (ít nhất 5 ký tự).' });
    }
  }),
};

// Sửa đánh giá của mình (trong 7 ngày): ít nhất 1 trong 2 trường. Xoá chỉ cần :maDatSan.
exports.suaDanhGia = {
  params: z.object({ maDatSan: maSo }),
  body: z.object({
    soSao: z.number({ error: 'Vui lòng chọn số sao.' })
      .int('Vui lòng chọn số sao.')
      .min(1, 'Vui lòng chọn số sao.')
      .max(5, 'Số sao tối đa là 5.').optional(),
    noiDung: z.string({ error: 'Bình luận không hợp lệ.' }).trim()
      .max(1000, 'Bình luận tối đa 1000 ký tự.').optional(),
  }).refine((duLieu) => duLieu.soSao !== undefined || duLieu.noiDung !== undefined, {
    message: 'Cần sửa số sao hoặc bình luận.',
    path: ['soSao'],
  }),
};
exports.xoaDanhGia = { params: z.object({ maDatSan: maSo }) };

const LY_DO_BAO_CAO = ['inappropriate', 'misleading', 'spam', 'harassment', 'fraud', 'other'];
// Báo cáo bài tìm người / đội nhóm; UNIQUE trong BaoCaoViPham bảo đảm mỗi khách chỉ báo một lần/đối tượng.
exports.baoCaoCongDong = {
  body: z.object({
    loaiDoiTuong: z.enum(['player_post', 'team'], { error: 'loaiDoiTuong chỉ nhận: player_post, team.' }),
    maDoiTuong: maSo,
    // G11.E1 (NGHIEP_VU_G11 §10): mã lý do dùng chung FE/BE; FE phải gửi MÃ, không gửi nhãn tiếng Việt.
    lyDo: z.enum(LY_DO_BAO_CAO, {
      error: 'Lý do báo cáo không hợp lệ. Chỉ nhận: inappropriate, misleading, spam, harassment, fraud, other.',
    }),
    noiDung: z.string().trim().max(500, 'Nội dung tối đa 500 ký tự.').optional(),
  }).superRefine((d, ctx) => {
    // G11.E2: "Lý do khác" bắt buộc ghi chú ≥ 5 ký tự.
    if (d.lyDo === 'other' && (d.noiDung || '').length < 5) {
      ctx.addIssue({ code: 'custom', path: ['noiDung'], message: 'Vui lòng nhập chi tiết lý do khác (ít nhất 5 ký tự).' });
    }
  }),
};
