import { ConflictException, ServiceUnavailableException } from '@nestjs/common';
import { ClientKafka } from '@nestjs/microservices';
import { register } from 'prom-client';
import { NEVER, of, throwError } from 'rxjs';
import { Repository } from 'typeorm';
import { Order } from './order.entity';
import { OrdersService } from './orders.service';

describe('OrdersService', () => {
  const request = {
    productId: 1,
    quantity: 2,
    customerEmail: 'client@test.com',
  };
  const saved = {
    id: 10,
    ...request,
    status: 'confirmed',
    createdAt: new Date('2026-01-01T00:00:00Z'),
  };

  const repo = {
    create: jest.fn(),
    save: jest.fn(),
    find: jest.fn(),
    findOneBy: jest.fn(),
  };
  const checkAndReserve = jest.fn();
  const emit = jest.fn();
  let service: OrdersService;

  beforeEach(() => {
    jest.resetAllMocks();
    repo.create.mockImplementation((dto: object) => dto);
    repo.save.mockResolvedValue(saved);
    service = new OrdersService(
      repo as unknown as Repository<Order>,
      { getService: () => ({ checkAndReserve }) },
      { emit } as unknown as ClientKafka,
    );
    service.onModuleInit();
  });

  describe('when the stock is available', () => {
    beforeEach(() =>
      checkAndReserve.mockReturnValue(of({ available: true, message: '' })),
    );

    it('reserves the requested units and saves the order', async () => {
      await expect(service.create(request)).resolves.toBe(saved);

      expect(checkAndReserve).toHaveBeenCalledWith({
        productId: 1,
        quantity: 2,
      });
      expect(repo.save).toHaveBeenCalledWith(request);
    });

    it('publishes one order.created event with the order details', async () => {
      await service.create(request);

      expect(emit).toHaveBeenCalledTimes(1);
      const [topic, event] = emit.mock.calls[0] as [
        string,
        { key: string; value: string },
      ];
      expect(topic).toBe('order.created');
      expect(event.key).toBe('10');
      expect(JSON.parse(event.value)).toEqual({
        orderId: 10,
        productId: 1,
        quantity: 2,
        customerEmail: 'client@test.com',
        status: 'confirmed',
        createdAt: '2026-01-01T00:00:00.000Z',
      });
    });
  });

  it('refuses the order and explains why when stock is missing', async () => {
    checkAndReserve.mockReturnValue(
      of({ available: false, message: 'Insufficient stock' }),
    );

    await expect(service.create(request)).rejects.toThrow(
      new ConflictException('Insufficient stock'),
    );
    expect(repo.save).not.toHaveBeenCalled();
    expect(emit).not.toHaveBeenCalled();
  });

  it('fails after 3 seconds when the stock service does not answer', async () => {
    jest.useFakeTimers();
    try {
      checkAndReserve.mockReturnValue(NEVER);
      const result = expect(service.create(request)).rejects.toThrow(
        ServiceUnavailableException,
      );
      await jest.advanceTimersByTimeAsync(3000);
      await result;
    } finally {
      jest.useRealTimers();
    }
    expect(repo.save).not.toHaveBeenCalled();
  });

  it('does not save the order when the stock service returns an error', async () => {
    checkAndReserve.mockReturnValue(throwError(() => new Error('UNAVAILABLE')));

    await expect(service.create(request)).rejects.toThrow(
      ServiceUnavailableException,
    );
    expect(repo.save).not.toHaveBeenCalled();
    expect(emit).not.toHaveBeenCalled();
  });

  it('counts confirmed and refused orders separately', async () => {
    register.resetMetrics();
    checkAndReserve
      .mockReturnValueOnce(of({ available: true, message: '' }))
      .mockReturnValueOnce(of({ available: true, message: '' }))
      .mockReturnValueOnce(of({ available: false, message: 'no stock' }));

    await service.create(request);
    await service.create(request);
    await expect(service.create(request)).rejects.toThrow('no stock');

    const metrics = await register.metrics();
    expect(metrics).toContain('shop_orders_total{result="confirmed"} 2');
    expect(metrics).toContain('shop_orders_total{result="refused"} 1');
  });

  it('does not announce an order that could not be saved', async () => {
    checkAndReserve.mockReturnValue(of({ available: true, message: '' }));
    repo.save.mockRejectedValue(new Error('database down'));

    await expect(service.create(request)).rejects.toThrow('database down');
    expect(emit).not.toHaveBeenCalled();
  });
});
