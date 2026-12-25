#ifndef KINOS_FRAME_RATE_H_
#define KINOS_FRAME_RATE_H_

// Fait suivre à Flutter la cadence de l'écran le plus rapide. À appeler avant
// de créer la première FlView. Voir frame_rate.cc.
void kinos_match_frame_rate();

#endif  // KINOS_FRAME_RATE_H_
