const bcrypt = require('bcryptjs');
const SALT = 10;
exports.hash = (plain) => bcrypt.hash(plain, SALT);
exports.compare = (plain, hash) => bcrypt.compare(plain, hash);
