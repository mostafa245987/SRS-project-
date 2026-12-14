const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const serviceOrderService = require('../services/serviceOrderService');

const router = express.Router();

router.get(
  '/technician/orders',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const result = await serviceOrderService.getTechnicianAssignedOrders(req.user);
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(200).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/service-orders/:id',
  requireAuth,
  requireRole('CUSTOMER', 'TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await serviceOrderService.getOrderByIdForUser(orderId, req.user);
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(200).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/service-orders/:id/status',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const { newStatus } = req.body || {};
      const result = await serviceOrderService.startAssignedOrder(
        orderId,
        String(newStatus || '').trim(),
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

router.get(
  '/advisor/technicians',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await serviceOrderService.getActiveTechnicians();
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

router.put(
  '/service-orders/:id/assignment',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await serviceOrderService.assignTechnicianToOrder(
        orderId,
        req.body || {},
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

module.exports = router;
