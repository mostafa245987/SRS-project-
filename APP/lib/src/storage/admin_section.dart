/// The fields accepted by the existing admin endpoints. Stock changes belong
/// exclusively to the authorized restock workflow.
enum AdminSection {
  employees(
    'employees',
    'Employees & roles',
    'employee',
    'employeeId',
    'employees',
  ),
  services(
    'service-types',
    'Service types & prices',
    'service type',
    'serviceTypeId',
    'serviceTypes',
  ),
  parts('parts', 'Parts & reorder levels', 'part', 'partId', 'parts');

  const AdminSection(
    this.path,
    this.title,
    this.singular,
    this.idField,
    this.listField,
  );
  final String path, title, singular, idField, listField;

  Set<String> fields(bool creating) => switch (this) {
    employees => {
      'fullName',
      'role',
      if (creating) ...{
        'username',
        'password',
        'phone',
        'email',
        'specialty',
      } else
        'isActive',
    },
    services => {
      'name',
      'standardPrice',
      'description',
      'intervalDays',
      'intervalKm',
      'isActive',
    },
    parts => {'partNumber', 'name', 'unitPrice', 'reorderLevel', 'isActive'},
  };
}
