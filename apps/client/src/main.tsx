import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { JamOS } from "./JamOS";
import "@strawberry/ui/theme.css";

const root = document.getElementById("root");

if (!root) {
  throw new Error("JamOS requires a root element.");
}

createRoot(root).render(
  <StrictMode>
    <JamOS />
  </StrictMode>,
);
