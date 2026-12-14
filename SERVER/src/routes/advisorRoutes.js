const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const serviceOrderService = require('../services/serviceOrderService');

const router = express.Router();

router.get(
  '/advisor/intake-options',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (_req, res, next) => {
    try {
      const result = await serviceOrderService.getAdvisorIntakeOptions();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/advisor/orders',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (_req, res, next) => {
    try {
      const result = await serviceOrderService.getAdvisorOrders();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const idempotencyKey = req.get('Idempotency-Key') || null;
      const result = await serviceOrderService.createPendingServiceOrder(
        req.body || {},
        req.user,
        idempotencyKey
      );
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/service-orders/:id/estimated-completion',
  requireAuth,
  requireRole('SERVICE_ADVISOR', 'ADMIN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const hasField =
        req.body &&
        Object.prototype.hasOwnProperty.call(req.body, 'estimatedCompletion');
      if (!hasField) {
        return res
          .status(400)
          .json({ error: 'estimatedCompletion field is required (ISO-8601 or null)' });
      }
      const result = await serviceOrderService.updateEstimatedCompletion(
        orderId,
        req.body.estimatedCompletion
      );
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
