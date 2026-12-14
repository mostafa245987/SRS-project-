const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const estimateService = require('../services/estimateService');

const router = express.Router();

router.get(
  '/advisor/service-types',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (_req, res, next) => {
    try {
      const result = await estimateService.getActiveServiceTypes();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/service-orders/:id/details',
  requireAuth,
  requireRole('CUSTOMER', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await estimateService.getServiceOrderDetailsForUser(
        orderId,
        req.user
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

router.put(
  '/service-orders/:id/estimate',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await estimateService.publishEstimate(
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
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders/:id/estimate/decision',
  requireAuth,
  requireRole('CUSTOMER'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await estimateService.submitCustomerEstimateDecision(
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
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
