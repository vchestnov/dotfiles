Begin["MathTUI`Private`"];

qualifiedNames[context_] := Map[
    If[StringContainsQ[#, "`"], #, context <> #] &,
    Names[context <> "*"]
];

optionKeys[name_] := Cases[ToExpression[name, InputForm, Options],
    (Rule | RuleDelayed)[key_, _] :> ToString[Unevaluated[key], InputForm]];

argumentPattern[name_] := Replace["ArgumentsPattern" /. ToExpression[name, InputForm, SyntaxInformation],
    {pattern_List :> ToString[pattern, InputForm], _ -> ""}];

symbolNamePattern = RegularExpression["(?:[$A-Za-z][$A-Za-z0-9]*`)+[$A-Za-z][$A-Za-z0-9]*"];
formatUsage[text_String] := StringTake[StringTrim[StringReplace[text, WhitespaceCharacter .. -> " "]], UpTo[140]];

usageText[name_] := Replace[Quiet[ToExpression[name <> "::usage", InputForm]], {
    text_String :> formatUsage[text], _ -> ""
}];

(* Inspect the symbol's own message table first. Evaluating a missing
   MessageName can search the Wolfram message catalogs for every symbol. *)
liveUsageText[name_] := ToExpression[name, InputForm, Function[Null,
    Module[{messages = Quiet[Messages[#]]},
        If[FreeQ[messages, Verbatim[MessageName][_, "usage", _]],
            FirstCase[messages,
                Verbatim[RuleDelayed][Verbatim[HoldPattern][Verbatim[MessageName][_, "usage"]],
                    text_String] :> text, ""],
            Replace[Quiet[MessageName[#, "usage"]], Except[_String] -> ""]
        ]
    ],
    HoldAllComplete
]];

(* Query common numerical, symbolic, plotting, and I/O heads in the cache
   kernel. Enumerating options for arbitrary system heads can load packages. *)
optionHeads = {
    "Plot", "Plot3D", "ListPlot", "ListPlot3D", "ListLinePlot",
    "LogPlot", "LogLogPlot", "ParametricPlot", "ParametricPlot3D", "PolarPlot",
    "DensityPlot", "ContourPlot", "ContourPlot3D", "RegionPlot", "RegionPlot3D",
    "VectorPlot", "VectorPlot3D", "StreamPlot", "Histogram", "BarChart",
    "Graphics", "Graphics3D", "Show", "Graph", "Image",
    "Solve", "NSolve", "DSolve", "NDSolve", "Reduce", "Resolve",
    "Integrate", "NIntegrate", "Sum", "NSum", "FindRoot", "FindInstance",
    "Minimize", "NMinimize", "Maximize", "NMaximize", "LinearOptimization",
    "Simplify", "FullSimplify", "Factor", "Collect", "Cancel", "Together",
    "Series", "Limit", "Fourier", "FourierTransform", "LaplaceTransform",
    "InverseLaplaceTransform", "Import", "Export", "ReadList",
    "Dataset", "Grid", "Style", "Table", "ParallelTable", "Compile",
    "Interpolation", "Fit", "LinearModelFit", "NonlinearModelFit", "Get", "Needs",
    "List", "Map", "Apply", "Select", "ReplaceAll", "Fold", "Total"
};

(* Write bytes directly so formatting characters in usage messages cannot
   change the boundaries of the terminal's metadata records. *)
writeUTF8[stream_, text_] := BinaryWrite[stream, ToCharacterCode[text, "UTF8"], "UnsignedInteger8"];

systemOptions[] := Module[{keys, arguments, hint, name, stream},
    stream = OpenWrite[Environment["MATH_TUI_OPTIONS_OUTPUT"], BinaryFormat -> True];
    If[Head[stream] =!= OutputStream, Return[$Failed]];
    Do[
        Quiet[CheckAbort[
            (* The launcher uses Plot to validate the cache. Keep this core
               lookup independent of time limits on optional metadata. *)
            keys = If[name === "System`Plot", optionKeys[name],
                TimeConstrained[optionKeys[name], .1, {}]];
            keys = Select[keys, StringMatchQ[#, LetterCharacter ~~ WordCharacter ...] &];
            arguments = TimeConstrained[argumentPattern[name], .1, ""];
            hint = TimeConstrained[usageText[name], .1, ""];
            writeUTF8[stream, name <> "\t" <> StringRiffle[keys, ","] <>
                "\t" <> StringReplace[arguments, {"\t" -> " ", "\n" -> " "}] <>
                "\t" <> hint <> "\n"],
            Null
        ]],
        {name, "System`" <> # & /@ optionHeads}
    ];
    Close[stream];
];

encodeRecord[text_] := StringReplace[text, {"\\" -> "\\\\", "\t" -> "\\t", "\n" -> "\\n", "\r" -> "\\r"}];
decodeRecord[text_] := StringReplace[text, {"\\\\" -> "\\", "\\t" -> "\t", "\\n" -> "\n", "\\r" -> "\r"}];

(* The installed usage catalog wraps inline notebook boxes in these markers.
   Keep the boxes held and render the common text and layout boxes directly. *)
boxText[HoldComplete[text_String]] := text;
boxText[HoldComplete[RowBox[{items___}]]] := boxText[HoldComplete[items]];
boxText[HoldComplete[StyleBox[item_, ___]]] := boxText[HoldComplete[item]];
boxText[HoldComplete[SubscriptBox[item_, sub_, ___]]] :=
    boxText[HoldComplete[item]] <> "_" <> boxText[HoldComplete[sub]];
boxText[HoldComplete[SuperscriptBox[item_, sup_, ___]]] :=
    boxText[HoldComplete[item]] <> "^" <> boxText[HoldComplete[sup]];
boxText[HoldComplete[first_, rest__]] := boxText[HoldComplete[first]] <> boxText[HoldComplete[rest]];
boxText[HoldComplete[___]] := "";

systemHints[] := Module[{catalog, entries, stream, inlineBox, records},
    catalog = FileNameJoin[{$InstallationDirectory, "SystemFiles", "Kernel",
        "TextResources", "English", "Usage.m"}];
    entries = Quiet[ReadList[catalog, Hold[Expression]]];
    If[!ListQ[entries], Return[$Failed]];
    inlineBox = "\:f7c1\:f7c9\:f7c8" ~~ box : Shortest[___] ~~ "\:f7c0";
    records = Cases[entries,
        Hold[Verbatim[Set][Verbatim[MessageName][symbol_Symbol, "usage"], text_String]] :>
            Module[{name = "System`" <> SymbolName[Unevaluated[symbol]], hint},
                hint = formatUsage[StringReplace[text,
                    inlineBox :> Quiet[Check[boxText[ToExpression[box, InputForm, HoldComplete]], ""]]]];
                name <> "\t" <> encodeRecord[hint] <> "\n"
            ]
    ];
    stream = OpenWrite[Environment["MATH_TUI_HINTS_OUTPUT"], BinaryFormat -> True];
    If[Head[stream] =!= OutputStream, Return[$Failed]];
    writeUTF8[stream, StringJoin[records]];
    Close[stream];
];

installedContexts[] := Module[{paclets},
    paclets = Quiet[PacletFind["*", <|"Extension" -> "Kernel"|>]];
    If[ListQ[paclets], Select[Flatten[#["Context"] & /@ paclets], StringQ], {}]
];

startupCachePath[] := Module[{directory, profile},
    directory = Environment["MATH_TUI_STARTUP_CACHE"];
    If[!StringQ[directory], Return[None]];
    profile = Select[{"-noinit", "-nopaclet", "-nostartuppaclets"}, MemberQ[$CommandLine, #] &];
    FileNameJoin[{directory, "startup-usage-v2" <> StringJoin[profile]}]
];

readStartupUsage[path_] := Module[{stream, bytes, pairs},
    If[!StringQ[path] || !FileExistsQ[path], Return[<||>]];
    stream = Quiet[OpenRead[path, BinaryFormat -> True]];
    If[Head[stream] =!= InputStream, Return[<||>]];
    bytes = Quiet[BinaryReadList[stream, "UnsignedInteger8", Path -> {}]];
    Close[stream];
    If[!ListQ[bytes], Return[<||>]];
    pairs = (StringSplit[#, "\t", 2] &) /@ StringSplit[FromCharacterCode[bytes, "UTF8"], "\n"];
    Association[(decodeRecord[#[[1]]] -> decodeRecord[#[[2]]] &) /@ Select[pairs, Length[#] == 2 &]]
];

writeStartupUsage[path_, hints_] := Module[{temporary, stream, records, written},
    temporary = FileNameJoin[{DirectoryName[path], ".startup-usage-" <> CreateUUID[]}];
    stream = Quiet[OpenWrite[temporary, BinaryFormat -> True]];
    If[Head[stream] =!= OutputStream, Return[]];
    records = KeyValueMap[encodeRecord[#1] <> "\t" <> encodeRecord[#2] <> "\n" &, hints];
    written = Quiet[Check[writeUTF8[stream, StringJoin[records]]; Close[stream]; True, False]];
    If[written, Quiet[RenameFile[temporary, path, OverwriteTarget -> True]]];
    If[FileExistsQ[temporary], Quiet[DeleteFile[temporary]]];
];

(* Check the loaded definition even when the name is unchanged. Key the
   formatted text by its exact source so edited help invalidates that entry. *)
usageRecords[names_, startup_] := Module[{retained = <||>, text, hint, records},
    records = Map[Function[name,
        text = liveUsageText[name];
        If[text === "", Nothing,
            hint = Lookup[usageCache, text, Missing[]];
            If[MissingQ[hint], hint = formatUsage[text]];
            If[hint === "", Nothing,
                AssociateTo[retained, text -> hint];
                "U\t" <> name <> "\t" <> encodeRecord[hint]
            ]
        ]
    ], Select[names, StringMatchQ[#, symbolNamePattern] &]];
    If[startup && StringQ[startupCache] && retained =!= usageCache,
        With[{path = startupCache, hints = retained},
            SessionSubmit[writeStartupUsage[path, hints], Method -> "Idle"]
        ]
    ];
    usageCache = retained;
    records
];

update[startup_: False] := Module[{path, visible, contexts, records, stream, names, directories},
    path = Environment["MATH_TUI_SESSION_DATA"];
    If[!StringQ[path], Return[]];
    visible = DeleteDuplicates[Append[$ContextPath, $Context]];
    contexts = DeleteDuplicates[Join[visible, $Packages]];
    names = Flatten[qualifiedNames /@ DeleteCases[contexts, "System`" | "MathTUI`Private`"]];
    directories = Select[Quiet[ExpandFileName /@ Select[Flatten[$Path], StringQ]], StringQ];
    records = Join[
        {"D\t" <> encodeRecord[Directory[]], "H\t" <> encodeRecord[$HomeDirectory]},
        ("P\t" <> encodeRecord[#] & /@ DeleteDuplicates[directories]),
        ("K\t" <> # & /@ DeleteDuplicates[Join[$Packages, registeredContexts]]),
        ("C\t" <> # & /@ visible),
        ("S\t" <> # & /@ names),
        usageRecords[names, startup]
    ];
    If[records === lastRecords, Return[]];
    stream = OpenWrite[path, BinaryFormat -> True];
    If[Head[stream] =!= OutputStream, Return[]];
    writeUTF8[stream, StringRiffle[records, "\n"] <> "\n"];
    Close[stream];
    lastRecords = records;
];

post[result_] := Module[{value = previousPost[result]},
    Quiet[CheckAbort[update[], Null]];
    value
];

install[] := If[StringQ[Environment["MATH_TUI_SESSION_DATA"]],
    If[OwnValues[$Post] === {},
        previousPost = Identity,
        OwnValues[previousPost] = Replace[OwnValues[$Post],
            HoldPattern[RuleDelayed[_, body_]] :> (HoldPattern[previousPost] :> body), {1}]
    ];
    registeredContexts = If[MemberQ[$CommandLine, "-nopaclet"], {}, Quiet[CheckAbort[installedContexts[], {}]]];
    startupCache = startupCachePath[];
    usageCache = readStartupUsage[startupCache];
    $Post = post;
    Quiet[CheckAbort[update[True], Null]];
];

End[];
