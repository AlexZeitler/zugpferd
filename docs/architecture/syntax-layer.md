# Reader, Builder and the Layers Between (proof of concept)

How #117 reads, builds and converts invoices, for the discussion on #116.

```mermaid
flowchart LR
  subgraph incoming["Incoming: checks no rule"]
    xmlin["UBL or CII XML<br/>someone else's invoice"] --> reader["Reader<br/>strict parsing, one place"]
    reader --> reading["Model<br/>+ what was not read"]
  end

  subgraph outgoing["Outgoing: checks what is reasonable"]
    app["Application data<br/>and Target"] --> builder["Builder"]
  end

  subgraph semantic["Semantic model (EN 16931-1)"]
    document["Document<br/>business terms, frozen"]
    rules["Rules<br/>BR-DEC, BR-CL as pure functions"]
  end

  subgraph binding["Syntax bindings (EN 16931-3)"]
    ubl["UBL_2_1<br/>mapping, limits, serializer"]
    cii["CII_D16B<br/>mapping, limits, serializer"]
  end

  reading -->|converting| document
  builder --> document
  builder -.->|raises| rules
  document -.->|reports| rules
  document --> ubl --> xmlout["UBL XML"]
  document --> cii --> xmlout2["CII XML"]
  xmlout2 -.->|to_pdf| pdf["PDF/A-3"]
```

## The parts

| Part | What it does | What it does not |
|------|--------------|------------------|
| `Reader` | Parses XML strictly, in one place (`XmlInput`), finds the syntax, reads the business terms into a `Model`, lists what it did not read | Check a rule. A missing value is `nil` |
| `Builder` | Builds a document for a `Target` from the caller's data, and refuses what breaks a rule where it is given | Replace the validator |
| `Document` | Holds the business terms the serializers write, in neither syntax | Check anything |
| `Rules` | Answers for one value whether it keeps a rule | Raise, or know who asks |
| `SyntaxBinding` | Maps the business terms to one version of a syntax, and says what it has no place for | Know which values are allowed |
| `UBL::Converter`, `CII::Converter` | Read, write the other syntax, and return `xml`, `findings` and `unread` | Change or refuse a value because of a rule |

`Model` and `Document` stay apart: `Model` is the API for what was read and may change with it, `Document` is what the serializers need. An adapter on each side fills it, and as every member is required, one that forgets a term fails.

## No strings for closed sets

`SyntaxBinding`, `Specification`, `Builder::Target`, `Rules::CodeList`, `Rules::AmountRule` and `PDF::Profile` are closed sets of constants. What a document someone else wrote states, e.g. a code or BT-24, stays a String, as it can be anything.

`bin/generate-code-lists` generates the constants of `Rules::CodeList` with their codes from the CEN Schematron.

## How it is checked

| Test | What it shows |
|------|---------------|
| `test/integration/rules_test.rb` | For each code outside its list and an amount with three decimals, `Rules` names the same rule as the CEN Schematron, in UBL and CII |
| `test/unit/rules/` | The amount rules and code lists are those of the Schematron |
| `test/unit/reader_test.rb` | Of the 86 files of the XRechnung test suite, `unread` names the six that hold more than zugpferd reads |
| `test/unit/syntax/serializers_test.rb` | Both paths write byte for byte what the old writers wrote, for all 86 files |
| `test/integration/outgoing_to_xml_validation_test.rb` | What `Builder` builds is valid against XSD, CEN and XRechnung |
| `test/integration/conversion_test.rb` | Converted invoices are valid, nothing missing is made up, and lost content is reported |

## Not in it

- **The old writers** stay, to compare the new path with them. They go in the real change, and `strict:` with them.
- **The rules of #112**, with the levels of KoSIT by BT-24, would go into `Rules`. Until then `Builder` raises its other rules itself, and its warnings are empty.
- **`unread` looks at elements, not at attributes.**
- **Business terms are Strings** (`"BT-131"`) in errors and findings.
