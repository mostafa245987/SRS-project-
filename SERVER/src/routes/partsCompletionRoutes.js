const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const partsCompletionService = require('../services/partsCompletionService');

const router = express.Router();

function sendResult(res, result) {
  if (result.error) {
    return res.status(result.statusCode).json({
      error: result.error,
      ...(result.code ? { code: result.code } : {}),
    });
  }
  return res.status(result.statusCode).json(result.data);
}

router.get(
  '/parts',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await partsCompletionService.getActiveParts(req.user);
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/advisor/parts/:partId/restock',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const partId = Number(req.params.partId);
      if (!Number.isInteger(partId) || partId <= 0) {
        return res.status(400).json({ error: 'Invalid part ID' });
      }
      const result = await partsCompletionService.restockPart(
        partId,
        req.body,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/service-orders/:id/parts',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await partsCompletionService.getOrderParts(orderId, req.user);
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders/:id/parts',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await partsCompletionService.requestPartForOrder(
        orderId,
        req.body,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/service-orders/:id/parts/:partUsageId/mark-available',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      const partUsageId = Number(req.params.partUsageId);
      if (!Number.isInteger(orderId) || orderId <= 0 || !Number.isInteger(partUsageId) || partUsageId <= 0) {
        return res.status(400).json({ error: 'Invalid ID' });
      }
      const result = await partsCompletionService.markPartRequestAvailable(
        orderId,
        partUsageId,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/service-orders/:id/parts/:partUsageId/mark-unavailable',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      const partUsageId = Number(req.params.partUsageId);
      if (!Number.isInteger(orderId) || orderId <= 0 || !Number.isInteger(partUsageId) || partUsageId <= 0) {
        return res.status(400).json({ error: 'Invalid ID' });
      }
      const result = await partsCompletionService.markPartRequestUnavailableAndPause(
        orderId,
        partUsageId,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.patch(
  '/service-orders/:id/parts/:partUsageId/cancel',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      const partUsageId = Number(req.params.partUsageId);
      if (!Number.isInteger(orderId) || orderId <= 0 || !Number.isInteger(partUsageId) || partUsageId <= 0) {
        return res.status(400).json({ error: 'Invalid ID' });
      }
      const result = await partsCompletionService.cancelPartRequest(
        orderId,
        partUsageId,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders/:id/parts/:partUsageId/issue',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      const partUsageId = Number(req.params.partUsageId);
      if (!Number.isInteger(orderId) || orderId <= 0 || !Number.isInteger(partUsageId) || partUsageId <= 0) {
        return res.status(400).json({ error: 'Invalid ID' });
      }
      const result = await partsCompletionService.issuePartRequest(
        orderId,
        partUsageId,
        req.body,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders/:id/resume',
  requireAuth,
  requireRole('TECHNICIAN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await partsCompletionService.resumeServiceOrder(
        orderId,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/service-orders/:id/complete',
  requireAuth,
  requireRole('TECHNICIAN'),
  async (req, res, next) => {
    try {
      const orderId = Number(req.params.id);
      if (!Number.isInteger(orderId) || orderId <= 0) {
        return res.status(400).json({ error: 'Invalid service order ID' });
      }
      const result = await partsCompletionService.completeServiceOrder(
        orderId,
        req.user
      );
      return sendResult(res, result);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
