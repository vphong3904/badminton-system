// Đội nhóm — phần CÔNG KHAI: khách chưa đăng nhập vẫn xem được danh sách và chi tiết nhóm.
// Mọi thao tác khác (tham gia, tạo, sửa, chat, "của tôi"...) vẫn nằm ở routes/community.js và bắt buộc đăng nhập.
// Phải mount TRƯỚC routes/customer.js (router đó có cổng đăng nhập chặn mọi đường dẫn còn lại dưới /api/khach).
const router = require('express').Router();
const c = require('../controllers/communityController');
const { xacThucTuyChon } = require('../middlewares/auth');

router.get('/doi-nhom', xacThucTuyChon, c.lietKeDoi);
// 'cua-toi' (và mọi giá trị không phải số) KHÔNG thuộc phần công khai → nhường cho router cộng đồng có đăng nhập.
router.get('/doi-nhom/:id', (yeuCau, _phanHoi, goiTiep) =>
  (/^\d+$/.test(yeuCau.params.id) ? goiTiep() : goiTiep('route')), xacThucTuyChon, c.layDoi);

module.exports = router;
