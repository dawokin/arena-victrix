import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "./index.css";
import App from "./App";
import { detectTouchDevice, touchInput } from "./game/touchInput";

// Decide before the first paint, so a phone never flashes keyboard hints.
touchInput.setEnabled(detectTouchDevice());

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <App />
  </StrictMode>
);
