enum UserRole {
  admin('ADMIN', 'Administrator'),
  serviceAdvisor('SERVICE_ADVISOR', 'Service Advisor'),
  technician('TECHNICIAN', 'Technician'),
  customer('CUSTOMER', 'Customer');

  const UserRole(this.dbValue, this.label);
  final String dbValue;
  final String label;
}

enum JobStatus {
  pending('PENDING', 'Pending'),
  inService('IN_SERVICE', 'In Service'),
  waitingForParts('WAITING_FOR_PARTS', 'Waiting for Parts'),
  completed('COMPLETED', 'Completed'),
  delivered('DELIVERED', 'Delivered'),
  cancelled('CANCELLED', 'Cancelled');

  const JobStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;
}
