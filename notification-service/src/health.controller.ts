import { Controller, Get, ServiceUnavailableException } from '@nestjs/common';

@Controller('health')
export class HealthController {
  private kafkaStatus = 'disconnected';

  setKafkaStatus(status: string) {
    this.kafkaStatus = status;
  }

  @Get()
  check(): string {
    // Nest reports "rebalancing" when the consumer joins its group and does not
    // report "connected" again afterwards, so both mean that it is working.
    if (!['connected', 'rebalancing'].includes(this.kafkaStatus)) {
      throw new ServiceUnavailableException(`Kafka ${this.kafkaStatus}`);
    }
    return 'OK';
  }
}
