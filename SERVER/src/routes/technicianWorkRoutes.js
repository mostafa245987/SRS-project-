const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const technicianWorkService = require('../services/technicianWorkService');

const router = express.Router();

router.get(
  '/technician/orders/:id/work',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await technicianWorkService.getTechnicianOrderWork(
        orderId,
        req.user
      );
      if (result.error) {
        return res.status(result.statusCode).json({
          error: result.error,
          ...(result.code ? { code: result.code } : {}),
        });
      }
      return res.status(200).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/technician/orders/:id/items/:itemId',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      const itemId = Number(req.params.itemId);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      if (!Number.isInteger(itemId) || itemId <= 0) {
        return res.status(400).json({ error: 'Invalid checklist item ID' });
      }
      const result = await technicianWorkService.updateChecklistItem(
        orderId,
        itemId,
        req.body,
        req.user
      );
      if (result.error) {
        return res.status(result.statusCode).json({
          error: result.error,
          ...(result.code ? { code: result.code } : {}),
        });
      }
      return res.status(200).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/technician/orders/:id/work-logs',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await technicianWorkService.addOrderWorkLog(
        orderId,
        req.body,
        req.user
      );
      if (result.error) {
        return res.status(result.statusCode).json({
          error: result.error,
          ...(result.code ? { code: result.code } : {}),
        });
      }
      return res.status(201).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
