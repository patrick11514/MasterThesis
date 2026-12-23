import fs from "node:fs";

const content = (fs.readFileSync("acronyms.tex", "utf-8") as string)
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line.length > 0);

const getAcronym = (line: string) => {
    // \AddAcronym{API}{Application Programming Interface}
    const match = line.match(/\\AddAcronym\{([^}]+)\}\{([^}]+)\}/);
    if (match) {
        return {
            acronym: match[1],
            description: match[2],
        };
    }
};

const sorted = content.sort((a, b) => {
    const aAcronym = getAcronym(a);
    const bAcronym = getAcronym(b);

    if (aAcronym && bAcronym) {
        return aAcronym.acronym.localeCompare(bAcronym.acronym);
    }

    return 0;
});

fs.writeFileSync("acronyms.tex", sorted.join("\n") + "\n", "utf-8");
