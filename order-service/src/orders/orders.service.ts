import {
  ConflictException,
  Inject,
  Injectable,
  Logger,
  OnModuleInit,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ClientGrpc, ClientKafka } from '@nestjs/microservices';
import { InjectRepository } from '@nestjs/typeorm';
import { Counter } from 'prom-client';
import { catchError, firstValueFrom, Observable, timeout } from 'rxjs';
import { Repository } from 'typeorm';
import { CreateOrderDto } from './dto/create-order.dto';
import { Order } from './order.entity';

const STOCK_TIMEOUT_MS = 3000;

const orders = new Counter({
  name: 'shop_orders_total',
  help: 'Orders by result',
  labelNames: ['result'],
});
// Start both at 0 so that Prometheus also sees the first order.
orders.inc({ result: 'confirmed' }, 0);
orders.inc({ result: 'refused' }, 0);

interface StockServiceGrpc {
  checkAndReserve(data: {
    productId: number;
    quantity: number;
  }): Observable<{ available: boolean; message: string }>;
}

@Injectable()
export class OrdersService implements OnModuleInit {
  private readonly logger = new Logger(OrdersService.name);
  private stockGrpc: StockServiceGrpc;
  private stockClient: ClientGrpc;

  constructor(
    @InjectRepository(Order)
    private readonly repo: Repository<Order>,
    // ClientGrpc is an interface (no runtime value) — inject as object and cast
    @Inject('STOCK_SERVICE') stockClient: object,
    @Inject('KAFKA_CLIENT')
    private readonly kafkaClient: ClientKafka,
  ) {
    this.stockClient = stockClient as ClientGrpc;
  }

  onModuleInit() {
    this.stockGrpc =
      this.stockClient.getService<StockServiceGrpc>('StockService');
  }

  async create(dto: CreateOrderDto): Promise<Order> {
    const { available, message } = await firstValueFrom(
      this.stockGrpc
        .checkAndReserve({
          productId: dto.productId,
          quantity: dto.quantity,
        })
        .pipe(
          // Without a limit, the request hangs when stock-service is down.
          timeout(STOCK_TIMEOUT_MS),
          catchError((error: Error) => {
            this.logger.error(`stock-service failed: ${error.message}`);
            throw new ServiceUnavailableException(
              'The stock service is not available',
            );
          }),
        ),
    );

    if (!available) {
      orders.inc({ result: 'refused' });
      throw new ConflictException(message);
    }

    const order = await this.repo.save(this.repo.create(dto));
    orders.inc({ result: 'confirmed' });

    this.kafkaClient.emit('order.created', {
      key: String(order.id),
      value: JSON.stringify({
        orderId: order.id,
        productId: order.productId,
        quantity: order.quantity,
        customerEmail: order.customerEmail,
        status: order.status,
        createdAt: order.createdAt,
      }),
    });

    return order;
  }

  findAll(): Promise<Order[]> {
    return this.repo.find();
  }

  findOne(id: number): Promise<Order | null> {
    return this.repo.findOneBy({ id });
  }
}
