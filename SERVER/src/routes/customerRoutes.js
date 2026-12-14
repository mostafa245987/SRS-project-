const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const serviceOrderService = require('../services/serviceOrderService');

const router = express.Router();

router.get('/home', requireAuth, requireRole('CUSTOMER'), async (req, res, next) => {
  try {
    const result = await serviceOrderService.getCustomerHome(req.user.userId);
    if (result.error) {
      return res.status(result.statusCode).json({ error: result.error });
    }
    return res.status(200).json(result.data);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
