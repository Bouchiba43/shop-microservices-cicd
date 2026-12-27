import { ServiceUnavailableException } from '@nestjs/common';
import { HealthController } from './health.controller';

describe('HealthController', () => {
  it('is unavailable until Kafka is connected', () => {
    expect(() => new HealthController().check()).toThrow(
      ServiceUnavailableException,
    );
  });

  it.each([
    ['connected', true],
    ['rebalancing', true],
    ['disconnected', false],
    ['crashed', false],
    ['stopped', false],
  ])('when Kafka is %s, healthy is %p', (status, healthy) => {
    const controller = new HealthController();
    controller.setKafkaStatus(status);

    if (healthy) {
      expect(controller.check()).toBe('OK');
    } else {
      expect(() => controller.check()).toThrow(`Kafka ${status}`);
    }
  });
});
