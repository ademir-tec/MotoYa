/// Ready-made review messages: the passenger picks, never types (the
/// owner, 29 Sep 2026), so reviews stay clean and quick to leave. The
/// server keeps only these (functions/src/trips.ts, same lists).
const goodReviewMessages = [
  'Manejó con cuidado',
  'Llegó puntual',
  'Muy amable',
  'Me dio casco',
  'Moto limpia y en buen estado',
  'Conoce bien la ciudad',
];

const badReviewMessages = [
  'Manejó muy rápido',
  'Llegó tarde',
  'No me dio casco',
  'Moto en mal estado',
  'Fue descortés',
  'Tomó una ruta más larga',
];

/// The messages that fit [stars]: praise from 4 up, what to improve below.
List<String> reviewMessagesFor(int stars) =>
    stars >= 4 ? goodReviewMessages : badReviewMessages;
