const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const customerJourneyService = require('../services/customerJourneyService');

const router = express.Router();

// ── FR-01: Customer Management (SERVICE_ADVISOR only) ────────────────────────

router.get(
  '/advisor/customers',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.searchCustomers({
        query: req.query.q || '',
        includeInactive: req.query.includeInactive !== 'false',
      });
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/advisor/customers',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.createCustomer({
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

router.patch(
  '/advisor/customers/:customerId',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.updateCustomer({
        customerId: req.params.customerId,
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

router.post(
  '/advisor/customers/:customerId/deactivate',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.deactivateCustomer({
        customerId: req.params.customerId,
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

router.post(
  '/advisor/customers/:customerId/activation-token',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.issueCustomerActivationToken({
        customerId: req.params.customerId,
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

// Public owner activation with single-use expiring token
router.post('/auth/activate-customer', async (req, res, next) => {
  try {
    const result = await customerJourneyService.activateCustomerAccount({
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
});

// ── FR-02: Advisor-Only Vehicle Registration ─────────────────────────────────

router.post(
  '/advisor/customers/:customerId/vehicles',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.registerVehicle({
        customerId: req.params.customerId,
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

// ── FR-03 & FR-04: Appointments & Check-In Conversion ────────────────────────

router.get(
  '/service-types',
  requireAuth,
  requireRole('CUSTOMER', 'SERVICE_ADVISOR', 'ADMIN'),
  async (_req, res, next) => {
    try {
      const result = await customerJourneyService.listActiveServiceTypes();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/appointments',
  requireAuth,
  requireRole('CUSTOMER', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.listAppointments({
        actorUser: req.user,
      });
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/appointments',
  requireAuth,
  requireRole('CUSTOMER', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.bookAppointment({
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

router.post(
  '/appointments/:appointmentId/checkin',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.convertAppointmentToOrder({
        appointmentId: req.params.appointmentId,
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

// ── FR-15: Customer Vehicles & Maintenance History ───────────────────────────

router.get(
  '/customer/vehicles',
  requireAuth,
  requireRole('CUSTOMER'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.getCustomerVehicles({
        actorUser: req.user,
      });
      if (result.error) {
        return res.status(result.statusCode).json({ error: result.error });
      }
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/vehicles/:vehicleId/history',
  requireAuth,
  requireRole('CUSTOMER', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await customerJourneyService.getVehicleHistory({
        vehicleId: req.params.vehicleId,
        actorUser: req.user,
      });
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
