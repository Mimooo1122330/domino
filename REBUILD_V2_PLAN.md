# DominoAssistant V2 rebuild

## Goals
- Hard wall-clock budget: return a legal recommendation within 5 seconds.
- Never recommend a tile that is not confidently detected in the player's hand.
- Never guess board ends when the chain graph is ambiguous.
- Keep one state machine for hand, board, draws, passes, and round resets.
- Separate capture, recognition, state validation, and engine evaluation.

## Pipeline
1. Capture the host window in its current scene coordinate space.
2. Detect candidate tile rectangles using light/dim neutral-tile segmentation.
3. Read pips with scale-normalized connected components and confidence scores.
4. Build a board adjacency graph; derive ends from graph endpoints, not screen distance.
5. Validate the complete 28-tile inventory and reject inconsistent frames.
6. Reconcile the accepted frame with the previous frame to infer only observable changes.
7. Run bounded engine search with a deadline and return the best legal move.

## Safety rules
- An invalid/ambiguous frame produces a diagnostic status, never a stale move.
- Opponent hand counts are marked estimated unless explicitly visible.
- Every result includes samples, elapsed time, confidence, and validation errors.
