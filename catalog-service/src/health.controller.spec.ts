import { ServiceUnavailableException } from '@nestjs/common';
import { DataSource } from 'typeorm';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  const query = jest.fn();
  const controller = new HealthController({ query } as unknown as DataSource);

  it('answers OK when the database responds', async () => {
    query.mockResolvedValue([]);
    await expect(controller.check()).resolves.toBe('OK');
  });

  it('is unavailable when the database does not respond', async () => {
    query.mockRejectedValue(new Error('connection refused'));
    await expect(controller.check()).rejects.toThrow(
      ServiceUnavailableException,
    );
  });
});
