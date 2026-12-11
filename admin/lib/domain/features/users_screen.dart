enum ModuleUsersScreenFilter {
  all('Todos'),

  active('Activos'),

  suspended('Suspendidos'),

  banned('Baneados');

  const ModuleUsersScreenFilter(this.label);

  final String label;
}
