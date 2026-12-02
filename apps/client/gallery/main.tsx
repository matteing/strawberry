import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { Gallery } from "./Gallery";
import "@strawberry/ui/theme.css";

const root = document.getElementById("root");

if (!root) {
  throw new Error("The gallery requires a root element.");
}

createRoot(root).render(
  <StrictMode>
    <Gallery />
  </StrictMode>,
);
