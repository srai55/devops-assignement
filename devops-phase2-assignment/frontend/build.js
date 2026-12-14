// Small "build" step: copy src/ to dist/ and stamp the build time into the page.
const fs = require('fs');
fs.cpSync('src', 'dist', { recursive: true });
const page = fs.readFileSync('dist/index.html', 'utf8');
fs.writeFileSync('dist/index.html',
  page.replace('</body>', `  <small>Built ${new Date().toISOString()}</small>\n</body>`));
