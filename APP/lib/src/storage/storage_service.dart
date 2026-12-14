import 'auth_repository.dart';
import 'service_order_repository.dart';

/// Entry point bundling the in-memory auth repository and live API repository.
class StorageService {
  StorageService({
    AuthRepository? auth,
    ServiceOrderRepository? serviceOrders,
  })  : auth = auth ?? AuthRepository(),
        serviceOrders = serviceOrders ?? ServiceOrderRepository();

  final AuthRepository auth;
  final ServiceOrderRepository serviceOrders;
}
