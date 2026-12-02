const { thucHienGiaoDich } = require('../config/db');
const cauHinh = require('../config/env');
const hoanTienService = require('../services/hoanTienService');

// Job nền (G4.5): hạn hoàn tiền. Giờ so sánh là NOW() của MySQL.
//  - G9.C5: chu kỳ 1 phút. Khoản `processing`/`not_received` còn hạn → nhắc chủ sân theo mốc (`refund_expiring`:
//    hạn dài 2880/1440/720/360/60/30/10 (G17.F), hạn ngắn 20/10/5 phút trước HanHoan; mốc ≥ tổng hạn bị bỏ, mỗi khoản × mốc 1 lần).
//  - Qua HanHoan + refund_overdue_grace_minutes (mặc định 0) → `escalated` NGAY + báo Admin, khách, chủ sân (chủ sân: "quá hạn hoàn tiền", đúng 1 lần/khoản, G17.F4)
//    (thang bậc khóa nhận đặt mới: G5). Chủ sân vẫn hoàn được khi escalated.
let dangChay = false;

const chayMotLan = () => thucHienGiaoDich((ketNoi) => hoanTienService.chayJobHanHoan(ketNoi));

// Chạy định kỳ bằng setInterval (mặc định 1 phút, đổi bằng JOB_HAN_HOAN_PHUT). Không chạy khi NODE_ENV=test.
function batDauJob() {
  if (cauHinh.moiTruong === 'test') return null;
  const luot = async () => {
    if (dangChay) return;
    dangChay = true;
    try {
      const ketQua = await chayMotLan();
      if (ketQua.soNhac || ketQua.soLeoThang) {
        console.log(`[job-han-hoan] nhắc ${ketQua.soNhac} khoản, leo thang ${ketQua.soLeoThang} khoản`);
      }
    } catch (loi) {
      console.error('[job-han-hoan] Lỗi:', loi.message);
    } finally {
      dangChay = false;
    }
  };
  const hen = setInterval(luot, cauHinh.jobHanHoanPhut * 60 * 1000);
  hen.unref();
  luot();
  return hen;
}

module.exports = { chayMotLan, batDauJob };
