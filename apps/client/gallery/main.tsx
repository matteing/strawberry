import { AppStudy } from "./AppStudy";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { KeychainStudy } from "./KeychainStudy";
import { LayoutStudy } from "./LayoutStudy";
import { Gallery } from "./Gallery";
import "@strawberry/ui/theme.css";

const root = document.getElementById("root");

if (!root) {
  throw new Error("The gallery requires a root element.");
}

const study = new URLSearchParams(location.search).get("study");
let Example = Gallery;

if (study === "apps") {
  Example = AppStudy;
}

if (study === "keychain") {
  Example = KeychainStudy;
}

if (study === "layouts") {
  Example = LayoutStudy;
}

createRoot(root).render(
  <StrictMode>
    <Example />
  </StrictMode>,
);
