

/** RF-S32: what the business spends each month. */
export const expenseCategories = {
  cloud: 'Servicios en la nube',
  sms: 'SMS',
  maps: 'Google Maps',
  salaries: 'Sueldos',
  ads: 'Publicidad',
  office: 'Oficina',
  legal: 'Trámites y contador',
  other: 'Otros',
} as const;

export type ExpenseCategory = keyof typeof expenseCategories;
