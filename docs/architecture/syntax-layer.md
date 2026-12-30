# Syntax Layer (proof of concept)

What reading and writing share, and what they don't, as proposed on #116.

```mermaid
flowchart LR
  subgraph issuing["Issuing (strict)"]
    app["Application data<br/>and target"] --> outgoing["Outgoing::BillingDocument<br/>checks the rules and the limits<br/>of the target's syntax"]
    outgoing --> oadapter["Outgoing::SyntaxAdapter"]
  end

  subgraph reading["Reading (tolerant)"]
    xmlin["UBL or CII XML<br/>someone else's invoice"] --> readers["UBL::Reader / CII::Reader"]
    readers --> model["Model<br/>keeps what the document holds"]
  end

  subgraph converting["Converting (reports)"]
    model --> cadapter["Conversion::SyntaxAdapter"]
    cadapter --> check["Conversion::Check<br/>findings: BR-DEC, BR-CL"]
  end

  subgraph shared["Syntax layer: facts only, no policy"]
    sdoc["Syntax::Document<br/>frozen, every term required"]
    ubl["Syntax::UBL::Serializer"]
    cii["Syntax::CII::Serializer"]
    mapping["UBL::Mapping / CII::Mapping<br/>paths, order, code translations"]
    sdoc --> ubl
    sdoc --> cii
    mapping -.-> ubl
    mapping -.-> cii
  end

  mapping -.-> readers
  oadapter --> sdoc
  cadapter --> sdoc
  ubl --> xmlout["UBL XML"]
  cii --> xmlout2["CII XML"]
  xmlout2 -.->|to_pdf, profile of the target| pdf["PDF/A-3<br/>ZUGFeRD / Factur-X"]
```

## What is shared

- **`Syntax::Document`** and its parts: frozen `Data` values with exactly what the serializers write. Every member is required, so an adapter that forgets a business term raises `ArgumentError` instead of writing less.
- **`Syntax::UBL::Serializer`, `Syntax::CII::Serializer`**: the writers without any policy. They check no value, round no amount and refuse no code. They refuse only what the syntax has no place for (`UnwritableValueError`), e.g. a second preceding invoice in CII. Paths, order and code translations come from `UBL::Mapping` and `CII::Mapping`, which the readers use too.

## What is not shared

- **Issuing:** `Outgoing::SyntaxAdapter` hands what `Outgoing` checked and derived to the serializer. No `Model` in between.
  - **`target:`** (decision 1 of #116): `Outgoing::Target` names specification and syntax in one value, with the version, e.g. `:xrechnung_3_0_ubl`, `:zugferd_basic`. BT-24 follows from it. ZUGFeRD targets are CII only. `Target` is a closed set, the typesafe enum pattern without a dependency: one constant per target (`Target::XRECHNUNG_3_0_UBL`), `Target::ALL` by name, `Target.fetch(:xrechnung_3_0_ubl)`; `new`, `[]` and `with` are closed, so there is no target of one's own and no changed copy.
  - **Limits of the syntax where the document is built:** `Syntax::UBL::Limits` and `Syntax::CII::Limits` hold what a syntax has no place for. The serializers and `Outgoing` use the same ones, so a second preceding invoice for a CII target fails at `invoice.preceding_invoice`, not when the document is written.
  - **`document, warnings = BillingDocument.build(...)`** (decision 3): `Outgoing::Built` destructures as a pair. The warnings are empty here, as the rules whose level depends on the specification come with #112.
  - **`document.to_xml`** (decision 4) writes the syntax of the target; **`document.to_pdf(visual_pdf, embedder: ...)`** (decision 5) embeds it with the profile of the target, by default with `PDF::InMemoryEmbedder`.
- **No stringly typed syntax or profile:** `Zugpferd::SyntaxBinding::UBL` and `::CII` (EN 16931-3 calls them syntax bindings) are a closed set that knows reader, serializer, limits, code lists and root elements; `"UBL"`, `:ubl` and the branches on them are gone, also from `UnwritableValueError#syntax` and `PDF::Extractor::Result#syntax`. `Zugpferd::PDF::Profile` is a closed set of the ZUGFeRD / Factur-X versions and levels that exist, e.g. `Profile::ZUGFERD_2_1_XRECHNUNG`; the embedders take `profile:` instead of `version:` and `conformance_level:` strings, and `Target#pdf_profile` is one.
- **Converting:** `UBL::Converter` and `CII::Converter` detect the source syntax by the root element, read it into a `Model` (tolerant), hand it over with `Conversion::SyntaxAdapter` and write the target. `Conversion::Check` reports what the target's CEN Schematron will reject (amounts BR-DEC, code lists BR-CL), without refusing it: `result.xml`, `result.findings`. ZUGFeRD into UBL is refused, as ZUGFeRD exists in CII only.

## How it is verified

| Test | What it shows |
|------|---------------|
| `test/unit/syntax/serializers_test.rb` | For all 86 files of the XRechnung test suite (standard, extension, CIUS, CVD), in UBL and CII, the converting path writes byte for byte what the writers wrote. Same for outgoing documents that use every term `Outgoing` holds, through `to_xml`, without a `Model`. The serializers write `Stk` and `10.005` as they are. |
| `test/unit/conversion/check_test.rb` | `Conversion::Check` finds what the writers found with `strict: true`: every code mutation of `CodeMutations`, unrounded amounts, BT-81 once per credit transfer, and every file of the test suite, in UBL and CII. |
| `test/integration/outgoing_to_xml_validation_test.rb` | Every outgoing document is valid against XSD, CEN and XRechnung, as UBL and CII. |
| `test/unit/outgoing/target_test.rb` | Targets, BT-24 from the target, the BG-3 limit of CII where it is given and where the document is created, the pair from `build`, `to_pdf` for PDF targets only. |
| `test/integration/outgoing_to_pdf_test.rb` | `to_pdf` embeds the XML byte for byte with the profile of the target (XRECHNUNG, BASIC, EN 16931). veraPDF reports the output as PDF/A-3b compliant. |
| `test/integration/conversion_test.rb` | CII into UBL and UBL into CII are valid against XSD, CEN and XRechnung; `Stk` is written and reported; ZUGFeRD into UBL is refused. |

## Open for the real change

- **The old writers stay** in this proof of concept, so that the new path can be compared with them. In the real change `UBL::Writer` and `CII::Writer` go, as decision 4 of #116 has it, and the comparisons go with them.
- **`Model::DocumentTypes.credit_note?`** is the one place the serializers still read from `Model`: the credit note type codes are a fact and move into the syntax layer.
- **`Outgoing::BillingDocument#vat_breakdown`** still builds `Model::TaxSubtotal` values. The adapter only reads them; they become values of `Outgoing`.
- **#112** plugs in here: its rules stay in `Outgoing`, `Zugpferd::Specification` gives `Conversion::Check` the levels of the document's specification identifier (e.g. `Stk` is a warning in an XRechnung), and its checks in the writers are not needed.
