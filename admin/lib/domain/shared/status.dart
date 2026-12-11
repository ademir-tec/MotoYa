// The photos a driver sends, in the order support checks them.

const driverDocuments = {
  'selfie': 'Selfie',

  'dniFront': 'DNI (frente)',

  'dniBack': 'DNI (reverso)',

  'license': 'Licencia B-IIb',

  'soat': 'SOAT',

  'propertyCard': 'Tarjeta de propiedad',

  'motorbike': 'Moto con placa',

  'background': 'Antecedentes',

  'paymentQr': 'QR de Yape o Plin',
};

// The driver may leave these out (the rest are required).

const optionalDocuments = {'background', 'paymentQr'};

// What an approved driver asks to change (RF-C25).

const driverChangeKinds = {
  'motorbike': 'Cambió de moto',

  'color': 'Pintó su moto',

  'soat': 'Renovó el SOAT',

  'license': 'Renovó la licencia',

  'helmet': 'Casco para el pasajero',

  'paymentQr': 'Nuevo QR de Yape o Plin',
};

// Readable names for the actions in the history (section 10.4).

const auditActions = {
  'bootstrap_owner': 'Registro del dueño',

  'create_staff': 'Creó una cuenta del equipo',

  'activate_staff': 'Activó una cuenta del equipo',

  'deactivate_staff': 'Desactivó una cuenta del equipo',

  'driver_approve': 'Aprobó un conductor',

  'driver_observe': 'Observó un registro',

  'driver_reject': 'Rechazó un registro',

  'view_document': 'Vio un documento',

  'topup_confirm': 'Confirmó una recarga',

  'topup_reject': 'Rechazó una recarga',

  'suspend_account': 'Suspendió una cuenta',

  'reactivate_account': 'Reactivó una cuenta',

  'adjust_balance': 'Ajustó un saldo',

  'reveal_phone': 'Vio un celular completo',

  'update_pricing': 'Cambió tarifas',

  'reveal_identity': 'Vio el DNI y celular de un conductor',

  'add_expense': 'Registró un gasto',

  'delete_expense': 'Eliminó un gasto',

  'sos_take': 'Atendió un SOS',

  'sos_close': 'Cerró un SOS',

  'complaint_take': 'Tomó un reclamo',

  'complaint_close': 'Cerró un reclamo',

  'driver_change_approve': 'Aprobó un cambio de datos de un conductor',

  'driver_change_reject': 'Rechazó un cambio de datos de un conductor',

  'suggestion_read': 'Leyó una sugerencia',

  'review_hidden': 'Ocultó una reseña',

  'review_shown': 'Volvió a mostrar una reseña',

  'export_finance': 'Exportó las finanzas',

  'mfa_enrolled': 'Activó su código de verificación',

  'sign_in': 'Ingresó al panel',
};
