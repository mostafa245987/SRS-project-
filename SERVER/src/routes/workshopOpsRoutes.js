const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const workshopOpsService = require('../services/workshopOpsService');

const router = express.Router();

// ── FR-12: Owner-Only Customer In-App Notifications ──────────────────────────

router.get(
  '/customer/notifications',
  requireAuth,
  requireRole('CUSTOMER'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.listCustomerNotifications({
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

router.patch(
  '/customer/notifications/:notificationId/read',
  requireAuth,
  requireRole('CUSTOMER'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.markNotificationRead({
        notificationId: req.params.notificationId,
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

// ── FR-11: Advisor Cancellations ─────────────────────────────────────────────

router.post(
  '/service-orders/:id/cancel',
  requireAuth,
  requireRole('SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.cancelServiceOrder({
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

// ── FR-16 / FR-17: Admin Workspace (ADMIN only) ──────────────────────────────

router.get(
  '/admin/overview',
  requireAuth,
  requireRole('ADMIN'),
  async (_req, res, next) => {
    try {
      const result = await workshopOpsService.getAdminOverview();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.get(
  '/admin/employees',
  requireAuth,
  requireRole('ADMIN'),
  async (_req, res, next) => {
    try {
      const result = await workshopOpsService.listEmployees();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/admin/employees',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.createEmployee({
        actorUser: req.user,
        body: req.body,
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

router.patch(
  '/admin/employees/:employeeId',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.updateEmployee({
        employeeId: req.params.employeeId,
        actorUser: req.user,
        body: req.body,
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
  '/admin/service-types',
  requireAuth,
  requireRole('ADMIN'),
  async (_req, res, next) => {
    try {
      const result = await workshopOpsService.listAllServiceTypes();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/admin/service-types',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.upsertServiceType({
        actorUser: req.user,
        body: req.body,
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

router.patch(
  '/admin/service-types/:serviceTypeId',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.upsertServiceType({
        serviceTypeId: req.params.serviceTypeId,
        actorUser: req.user,
        body: req.body,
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
  '/admin/parts',
  requireAuth,
  requireRole('ADMIN'),
  async (_req, res, next) => {
    try {
      const result = await workshopOpsService.listAllParts();
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

router.post(
  '/admin/parts',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.upsertPart({
        actorUser: req.user,
        body: req.body,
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

router.patch(
  '/admin/parts/:partId',
  requireAuth,
  requireRole('ADMIN'),
  async (req, res, next) => {
    try {
      const result = await workshopOpsService.upsertPart({
        partId: req.params.partId,
        actorUser: req.user,
        body: req.body,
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

// ── FR-18: Evaluate Rule-Based Maintenance Reminders ─────────────────────────

router.post(
  '/admin/reminders/evaluate',
  requireAuth,
  requireRole('ADMIN', 'SERVICE_ADVISOR'),
  async (req, res, next) => {
    try {
      const vid =
        req.body && req.body.vehicleId ? Number(req.body.vehicleId) : null;
      const result = await workshopOpsService.evaluateMaintenanceReminders({
        vehicleId: Number.isInteger(vid) && vid > 0 ? vid : null,
      });
      return res.status(result.statusCode).json(result.data);
    } catch (err) {
      return next(err);
    }
  }
);

module.exports = router;
