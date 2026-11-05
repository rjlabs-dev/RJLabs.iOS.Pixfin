import type React from "react";
import type { SearchProps } from "../types";
import { CompanionArtwork } from "../creative/CompanionArtwork";

export const SearchResults: React.FC<SearchProps> = (props) => <CompanionArtwork {...props} placement="search" />;
