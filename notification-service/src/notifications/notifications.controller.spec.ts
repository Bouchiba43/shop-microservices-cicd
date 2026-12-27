import { Logger } from '@nestjs/common';
import { NotificationsController } from './notifications.controller';

describe('NotificationsController', () => {
  const event = {
    orderId: 10,
    productId: 1,
    quantity: 2,
    customerEmail: 'client@test.com',
    status: 'confirmed',
    createdAt: '2026-01-01T00:00:00.000Z',
  };
  const controller = new NotificationsController();
  let log: jest.SpyInstance;

  beforeEach(() => {
    log = jest.spyOn(Logger.prototype, 'log').mockImplementation();
  });
  afterEach(() => log.mockRestore());

  it('confirms the order to the customer', () => {
    controller.handleOrderCreated(event);

    expect(log).toHaveBeenCalledWith(
      expect.stringContaining(
        'Confirmation sent to client@test.com for order 10',
      ),
    );
  });

  it('also accepts the event as JSON text', () => {
    controller.handleOrderCreated(
      JSON.stringify(event) as unknown as typeof event,
    );

    expect(log).toHaveBeenCalledWith(expect.stringContaining('for order 10'));
  });
});
