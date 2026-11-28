// Wrap async handlers so a rejected promise reaches the Express
// error middleware in api/index.js.
export const ah = (fn) => (req, res, next) =>
  Promise.resolve(fn(req, res, next)).catch(next);
