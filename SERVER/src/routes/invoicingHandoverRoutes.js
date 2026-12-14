const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const invoicingHandoverService = require('../services/invoicingHandoverService');

const router = express.Router();

// FR-13: Generate invoice for a COMPLETED service order (SERVICE_ADVISOR only)
router.post(
  '/service-orders/:id/invoice',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await invoicingHandoverService.generateInvoice({
        serviceOrderId: req.params.id,
        actorUser: req.user,
        body: req.body,
      });
      if (result.error) {
        return res
          .status(result.statusCode)
          .json({ error: result.error, ...(result.code ? { code: result.code } : {}) });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

// FR-13: View invoice (SERVICE_ADVISOR or owning CUSTOMER; TECHNICIAN -> 403)
router.get(
  '/service-orders/:id/invoice',
  requireAuth,
  requireRole('SERVICE_ADVISOR', 'CUSTOMER'),
  async (req, res, next) => {
    try {
      const result = await invoicingHandoverService.getInvoiceForOrder({
        serviceOrderId: req.params.id,
        actorUser: req.user,
      });
      if (result.error) {
        return res
          .status(result.statusCode)
          .json({ error: result.error, ...(result.code ? { code: result.code } : {}) });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

// FR-13: Record simulated local workshop payment (SERVICE_ADVISOR only, per-invoice Idempotency-Key)
router.post(
  '/service-orders/:id/invoice/payments',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      if (require('../config/env').hosted) {
        return res.status(403).json({error:'Simulated payments are disabled'});
      }
      const result = await invoicingHandoverService.recordSimulatedPayment({
        serviceOrderId: req.params.id,
        actorUser: req.user,
        idempotencyKeyHeader: req.get('Idempotency-Key'),
        body: req.body,
      });
      if (result.error) {
        return res
          .status(result.statusCode)
          .json({ error: result.error, ...(result.code ? { code: result.code } : {}) });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

// FR-14: Record vehicle handover and transition COMPLETED -> DELIVERED (SERVICE_ADVISOR only)
router.post(
  '/service-orders/:id/deliver',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await invoicingHandoverService.deliverServiceOrder({
        serviceOrderId: req.params.id,
        actorUser: req.user,
        body: req.body,
      });
      if (result.error) {
        return res
          .status(result.statusCode)
          .json({ error: result.error, ...(result.code ? { code: result.code } : {}) });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
