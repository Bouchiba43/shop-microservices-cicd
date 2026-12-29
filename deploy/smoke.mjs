// Quick check of a deployment, run by deploy/deploy.sh against the gateway.
// It changes no data, so it is also safe in production.
const GATEWAY = process.env.GATEWAY ?? 'http://gateway:8080';

async function call(path, body) {
  const res = await fetch(GATEWAY + path, {
    method: body ? 'POST' : 'GET',
    headers: { 'Content-Type': 'application/json' },
    body: body && JSON.stringify(body),
    signal: AbortSignal.timeout(10_000),
  });
  return { status: res.status, text: await res.text() };
}

function check(name, actual, expected) {
  if (actual !== expected) {
    throw new Error(`${name}: expected ${expected}, got ${actual}`);
  }
  console.log(`OK  ${name}: ${actual}`);
}

try {
  check('/health', (await call('/health')).text, 'OK');

  const version = JSON.parse((await call('/version')).text);
  check('version', version.version, process.env.VERSION);
  check('environment', version.environment, process.env.EXPECTED_ENV);

  // Goes through the order service, the stock service and the database.
  const [product] = JSON.parse((await call('/api/catalog/products')).text);
  if (!product) throw new Error('there is no product to test an order');
  const order = await call('/api/orders', {
    productId: product.id,
    quantity: 2_000_000_000,
    customerEmail: 'smoke@test.com',
  });
  check('impossible order', order.status, 409);
} catch (error) {
  console.error(`FAILED  ${error.message}`);
  process.exit(1);
}
