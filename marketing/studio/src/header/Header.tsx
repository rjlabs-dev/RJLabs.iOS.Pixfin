import type React from "react";
import type { HeaderProps } from "../types";
import { CompanionArtwork } from "../creative/CompanionArtwork";

export const Header: React.FC<HeaderProps> = (props) => <CompanionArtwork {...props} placement="header" />;
