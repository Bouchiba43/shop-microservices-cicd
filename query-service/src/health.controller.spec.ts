import { HttpService } from '@nestjs/axios';
import { of, throwError } from 'rxjs';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  const get = jest.fn();
  const controller = new HealthController({ get } as unknown as HttpService);

  it('answers OK when the four services are healthy', async () => {
    get.mockReturnValue(of({ data: 'OK' }));

    await expect(controller.check()).resolves.toBe('OK');
    expect(get).toHaveBeenCalledTimes(4);
  });

  it('names every service that is down', async () => {
    get.mockImplementation((url: string) =>
      url.includes('3003') || url.includes('3004')
        ? throwError(() => new Error('connection refused'))
        : of({ data: 'OK' }),
    );

    await expect(controller.check()).rejects.toThrow(
      'Unavailable: stock, notification',
    );
  });
});
