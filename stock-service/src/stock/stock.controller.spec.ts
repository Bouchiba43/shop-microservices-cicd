import { StockController } from './stock.controller';
import { StockStore } from './stock.store';

describe('StockController', () => {
  const store = { reserve: jest.fn(), getStock: jest.fn() };
  const controller = new StockController(store as unknown as StockStore);

  beforeEach(() => jest.resetAllMocks());

  it('reserves the units when there is enough stock', async () => {
    store.reserve.mockResolvedValue(true);

    const answer = await controller.checkAndReserve({
      productId: 1,
      quantity: 2,
    });

    expect(answer.available).toBe(true);
    expect(store.reserve).toHaveBeenCalledWith(1, 2);
  });

  it('refuses an order larger than the stock and says what is left', async () => {
    store.reserve.mockResolvedValue(false);
    store.getStock.mockResolvedValue(3);

    await expect(
      controller.checkAndReserve({ productId: 1, quantity: 4 }),
    ).resolves.toEqual({
      available: false,
      message: 'Insufficient stock for product 1: requested 4, available 3',
    });
  });

  it('reports a product that is out of stock as insufficient, not missing', async () => {
    store.reserve.mockResolvedValue(false);
    store.getStock.mockResolvedValue(0);

    const answer = await controller.checkAndReserve({
      productId: 1,
      quantity: 1,
    });

    expect(answer.message).toContain('Insufficient stock');
  });

  it('refuses an unknown product', async () => {
    store.reserve.mockResolvedValue(false);
    store.getStock.mockResolvedValue(null);

    await expect(
      controller.checkAndReserve({ productId: 999, quantity: 1 }),
    ).resolves.toEqual({ available: false, message: 'Product 999 not found' });
  });

  it.each([0, -5, 1.5])(
    'refuses a quantity of %p without touching the stock',
    async (quantity) => {
      const answer = await controller.checkAndReserve({
        productId: 1,
        quantity,
      });

      expect(answer.available).toBe(false);
      expect(store.reserve).not.toHaveBeenCalled();
    },
  );

  it('accepts a product id sent as text, as gRPC does for int64', async () => {
    store.reserve.mockResolvedValue(true);

    await controller.checkAndReserve({
      productId: '7' as unknown as number,
      quantity: 1,
    });

    expect(store.reserve).toHaveBeenCalledWith(7, 1);
  });
});
