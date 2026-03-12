const router = require('express').Router();
const ctrl = require('../controllers/phone.controller');

router.get('/', ctrl.list);       // รวม default + ของผู้ใช้
router.post('/', ctrl.create);    // เพิ่มของผู้ใช้
router.put('/:id', ctrl.update);  // แก้ของผู้ใช้
router.delete('/:id', ctrl.remove);// ลบ(archive) ของผู้ใช้

module.exports = router;
