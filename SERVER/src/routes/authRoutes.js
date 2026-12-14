const express = require('express');
const authService = require('../services/authService');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

router.post('/login', async (req, res, next) => {
  try {
    const { username, password } = req.body || {};
    if (!username || !password) {
      return res
        .status(400)
        .json({ error: 'Username and password are required' });
    }
    const result = await authService.login(String(username).trim(), String(password));
    if (result.error) {
      return res.status(result.statusCode).json({ error: result.error });
    }
    return res.status(200).json(result.data);
  } catch (err) {
    return next(err);
  }
});

router.get('/me', requireAuth, (req, res) => {
  return res.status(200).json({
    user: {
      userId: req.user.userId,
      username: req.user.username,
      role: req.user.role,
    },
  });
});

module.exports = router;
