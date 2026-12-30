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
    rules["Rules<br/>pure functions of a value"]
  end

  subgraph binding["Syntax bindings (EN 16931-3)"]
    ubl["UBL_2_1<br/>mapping, limits, serializer"]
    cii["CII_D16B<br/>mapping, limits, serializer"]
  end

  reading -->|converting| document
  builder --> document
  builder -.->|raises fatal, returns warnings| rules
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

## Rules

Three questions, each with one place:

| Question | Answered by |
|----------|-------------|
| Does this value break the rule? | `Rules::Rule`, a function of the value |
| In which syntax? | `Rules::Condition`, which names an array of syntaxes |
| How severe is that? | `Rules::RuleSet` of the specification: `Level::FATAL` or `Level::WARNING` |

```ruby
# The same in every syntax
NET_PRICE = Rule.new(ids: ["BR-27"], business_term: "BT-146", requirement: "a price is 0 or more") do |price|
  price.nil? || !price.negative?
end

# VAT category L, whose rate the two Schematrons test differently
rate_conditions: [
  Condition.new(syntaxes: [SyntaxBinding::UBL_2_1]) { |rate| !rate.nil? && !rate.negative? },
  Condition.new(syntaxes: [SyntaxBinding::CII_D16B]) { |rate| !rate.nil? && rate.positive? }
]
```

`Builder` asks a rule where a value is given. The syntax is not known there, so it refuses only what every syntax refuses. Where the document is created, it asks again with the syntax and the specification of the target: a fatal finding raises, the others are the `warnings` of `document, warnings = Builder.build(...)`.

`PEPPOL-EN16931-R110` shows this for a rule about several values: a line period that starts before the invoicing period raises for an XRechnung and is a warning for ZUGFeRD.

## No strings for closed sets

`SyntaxBinding`, `Specification`, `Builder::Target`, `Rules::CodeList`, `Rules::VatCategory`, `Rules::Level` and `PDF::Profile` are closed sets of constants. What a document someone else wrote states, e.g. a code or BT-24, stays a String, as it can be anything.

`bin/generate-code-lists` generates the constants of `Rules::CodeList` with their codes from the CEN Schematron.

## How it is checked

| Test | What it shows |
|------|---------------|
| `test/integration/rules_test.rb` | For each change that breaks a rule, `Rules` and the CEN Schematron find the same rules, in UBL and CII. In the test suite `Rules` finds nothing the Schematron does not |
| `test/unit/rules/` | Each rule with values that keep it and that break it; a rule without such a test fails. Amounts and code lists are those of the Schematron |
| `test/unit/builder/target_test.rb` | The same broken rule raises for one target and is a warning for another |
| `test/unit/reader_test.rb` | Of the 86 files of the XRechnung test suite, `unread` names the six that hold more than zugpferd reads |
| `test/unit/syntax/serializers_test.rb` | Both paths write byte for byte what the old writers wrote, for all 86 files |
| `test/integration/outgoing_to_xml_validation_test.rb` | What `Builder` builds is valid against XSD, CEN and XRechnung |
| `test/integration/conversion_test.rb` | Converted invoices are valid, nothing missing is made up, and lost content is reported |

## Not in it

- **The old writers** stay, to compare the new path with them. They go in the real change, and `strict:` with them.
- **The other rules of #112**: those about several values, and KoSIT's levels for the code lists, generated from its `scenarios.xml`. Until then `Builder` does not refuse a code outside its list, except a VAT category.
- **Two refusals are stricter than the validator**: a line net amount more than 0.02 off (PEPPOL-EN16931-R120, a warning in XRechnung), and a VAT amount other than 0 at a rate of 0.
- **`unread` looks at elements, not at attributes.**
- **Business terms are Strings** (`"BT-131"`) in errors and findings.
