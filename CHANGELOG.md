# Changelog

## [Unreleased]

### Added

- Experimental: `PDF::IncrementalEmbedder#embed(pdf:, xml:, version:, conformance_level:, declare_pdfa:, xml_modified_at:)` embeds the XML without Ghostscript, as an incremental update, and returns the PDF/A-3 as a String; it takes a String or IO. It converts and repairs nothing, so the PDF must declare PDF/A-2 or PDF/A-3, e.g. as LibreOffice exports it, or the caller vouches for it with `declare_pdfa: true`, e.g. for Chrome (Ferrum, Grover) or Prawn output. It checks a few rules it can read off the PDF and what its pages paint, such as embedded fonts, annotation flags and appearance streams, DeviceCMYK colours and missing glyphs, and raises `NotPdfA` otherwise; each problem names its clause of ISO 19005-3. These checks do not validate PDF/A: a PDF whose glyph widths disagree with its font programs or that uses a blend mode ISO 32000-1 does not define passes them, and its output is no PDF/A, so validate the output with veraPDF. `IncrementalEmbedder::CHECKS` lists the checks with their clause and scope, `NOT_CHECKED` what they leave out. Its errors inherit from `Zugpferd::PDF::EmbedError`, as `Embedder`'s do. Needs the `pdf-reader` gem. `PDF::Embedder` is unchanged. Its API may change
- `to_h`, `as_json` and `to_json` for every model (`Model::Serializable`), the same for documents read from UBL and CII. Every attribute is there, an unset one as `nil`. JSON has no decimal, date or binary type: amounts, prices, quantities and percentages are decimal strings as the writers write them (`"100.5"`), dates are ISO 8601, the attached document (BT-125) is Base64
- `Zugpferd.configure { |config| ... }` sets defaults for the whole application, e.g. in a Rails initializer; a keyword argument still wins for one object. `Zugpferd::Configuration`, an immutable `Data` class, lists every setting as a member; `configure` yields a builder with a setter for each and builds a new configuration from it. Its first setting is `zugferd_ps_path` for `PDF::Embedder` and `PDF::InMemoryEmbedder`. `Zugpferd.reset_configuration!` goes back to the defaults
- `UBL::Writer.new(strict: true)` and `CII::Writer.new(strict: true)` raise `Zugpferd::StrictError` for the amounts with more than two decimals (BR-DEC-01 to BR-DEC-28), e.g. an unrounded `10.005`, instead of writing them. It is raised once per document, and `#findings` holds one `Zugpferd::InvalidValueError` per amount, with its business term. Prices, quantities and percentages are not checked: no business rule limits their decimals. Off by default
- With `strict: true`, `UBL::Writer` and `CII::Writer` also refuse a code that is not in its code list of EN 16931 (BR-CL-01, BR-CL-03 to BR-CL-05, BR-CL-07, BR-CL-10, BR-CL-14, BR-CL-16 to BR-CL-20, BR-CL-22 to BR-CL-25), e.g. `Stk` instead of `C62` as unit code (BT-130): each is a finding of the `Zugpferd::StrictError`, with the business term and the rule. The lists are generated from the CEN Schematron by `bin/generate-code-lists`
- `Zugpferd::Outgoing::BillingDocument` for an invoice or credit note to be issued: it derives the totals (BT-106 to BT-115) and the VAT breakdown (BG-23) from its lines, allowances and charges, so they cannot contradict them; the VAT amount of a category (BT-117) may be given instead, within BR-CO-17. `BillingDocument.build` gives parties, lines, allowances and charges in nested blocks. `Outgoing` uses no class of `Model`: each value checks its rules of EN 16931 where it is given and raises `Zugpferd::BusinessRuleError`, which names the rule and the business term: amounts with at most two decimals (BR-DEC), prices of 0 or more (BR-27), line net amounts within 0.02 of quantity × price (PEPPOL-EN16931-R120), VAT categories with the rate and exemption reason their code requires (`VatCategory.standard(19)`, `.exempt(...)` and others), seller and buyer with name, postal address and country code (BR-06 to BR-11), a seller the buyer can identify (BR-CO-26), payment instructions without a partial group (BR-50, BT-87 in BG-18), and invoicing and line periods whose end is not before their start. The writers take a `BillingDocument` as it is. The rules apply to what is issued: a document from someone else that breaks one is still read as it is
- UBL and CII readers and writers read and write every business term of EN 16931 they dropped before ([#94](https://github.com/zugpferd-dev/zugpferd/issues/94)). Before, a document read and written again lost them without notice; a seller with no VAT identifier of their own but a tax representative then failed BR-S-02 and the other rules of their VAT category. The new terms:
  - the seller tax representative party (BG-11) with its postal address (BG-12): `BillingDocument#seller_tax_representative`, `Model::SellerTaxRepresentative`, `Model::SellerTaxRepresentativeAddress` ([#91](https://github.com/zugpferd-dev/zugpferd/issues/91))
  - the payee (BG-10): `BillingDocument#payee`, `Model::Payee`, with the payee identifier (BT-60) and legal registration identifier (BT-61) as `Model::Identifier` ([#92](https://github.com/zugpferd-dev/zugpferd/issues/92))
  - the value added tax point date (BT-7) and its code (BT-8): `BillingDocument#tax_point_date`, `#tax_point_date_code`. The model holds the code of UNTDID 2005 (`"3"`, `"35"`, `"432"`), as UBL does; the CII reader and writer translate the codes of UNTDID 2475 that CII uses (`"5"`, `"29"`, `"72"`). A code in neither list stays as it is ([#103](https://github.com/zugpferd-dev/zugpferd/issues/103))
  - the receiving advice reference (BT-15), despatch advice reference (BT-16), tender or lot reference (BT-17) and invoiced object identifier (BT-18) with its scheme (BT-18-1) ([#104](https://github.com/zugpferd-dev/zugpferd/issues/104))
  - the invoice note subject code (BT-21), see `notes` under Changed. UBL has no element for it: the writer puts it before the note as `#AAI#`, the reader takes it from there, as BR-CL-08 of the CEN Schematron does ([#105](https://github.com/zugpferd-dev/zugpferd/issues/105))
  - the deliver to party name (BT-70) and deliver to location identifier (BT-71), see `delivery` under Changed ([#106](https://github.com/zugpferd-dev/zugpferd/issues/106))
  - the payment means text (BT-82): `PaymentInstructions#payment_means_text` ([#107](https://github.com/zugpferd-dev/zugpferd/issues/107))
  - the referenced purchase order line (BT-132) and the line buyer accounting reference (BT-133): `LineItem#purchase_order_line_reference`, `#buyer_accounting_reference` ([#108](https://github.com/zugpferd-dev/zugpferd/issues/108))
  - the item price discount (BT-147) and gross price (BT-148): `Price#discount_amount`, `#gross_amount` ([#109](https://github.com/zugpferd-dev/zugpferd/issues/109))
  - the buyer's item identifier (BT-156), item standard identifier (BT-157), item country of origin (BT-159) and item attributes (BG-32): `Item#buyers_identifier`, `#standard_identifier`, `#origin_country_code`, `#item_attributes` with `Model::ItemAttribute` ([#110](https://github.com/zugpferd-dev/zugpferd/issues/110))
  - every credit transfer (BG-17), see `credit_transfers` under Changed
- `Zugpferd::Outgoing` checks the rules of EN 16931 and XRechnung that need several values of a document, where the document is created (`Outgoing::DocumentRules`), each as the UBL and the CII Schematron test it: the VAT identifiers each VAT category requires of seller, seller tax representative and buyer (x-02 to x-04, [#95](https://github.com/zugpferd-dev/zugpferd/issues/95)), O without other categories and K with its delivery data (BR-O-11 to BR-O-14, BR-IC-11, BR-IC-12, [#96](https://github.com/zugpferd-dev/zugpferd/issues/96)), a due date or payment terms for an amount due above 0 (BR-CO-25), the VAT accounting currency with its VAT total (BR-53, PEPPOL-EN16931-R005, R055, [#100](https://github.com/zugpferd-dev/zugpferd/issues/100)), line periods inside the invoicing period (PEPPOL-EN16931-R110, R111) and a payee other than the seller (BR-17). The rules of Peppol among them, R005, R055, R110 and R111, are fatal for an XRechnung and warnings otherwise
- `Outgoing::Payee` (BG-10) and `Outgoing::SellerTaxRepresentative` (BG-11) with `Outgoing::SellerTaxRepresentativeAddress` (BG-12), as `payee:` and `seller_tax_representative:` of `Outgoing::BillingDocument` and in `build`. They require a name (BR-17, BR-18), the representative a VAT identifier (BR-56) and a postal address with a country code (BR-19, BR-20) ([#91](https://github.com/zugpferd-dev/zugpferd/issues/91), [#92](https://github.com/zugpferd-dev/zugpferd/issues/92))
- `Outgoing::Seller#legal_registration_id` (BT-30) and `Outgoing::Buyer#legal_registration_id` (BT-47) are an `Outgoing::Identifier` with an optional scheme (BT-30-1, BT-47-1, BR-CL-11), as on the payee; `SellerBuilder` and `BuyerBuilder` set them with `legal_registration_id(value:, scheme:)`. BR-17 compares them with the payee's by value
- `Outgoing::AllowanceCharge` and `Outgoing::LineAllowanceCharge` require a reason or a reason code (BR-33, BR-38, BR-42, BR-44), and a base amount and a percentage together that fit the amount within 0.02, fatal for an XRechnung and a warning otherwise (PEPPOL-EN16931-R040 to R042, [#97](https://github.com/zugpferd-dev/zugpferd/issues/97))
- `Outgoing::BillingDocument` requires the number and the issue date (BR-02, BR-03), and refuses a specification identifier (BT-24), type code or currency code set to `nil` or blank (BR-01, BR-04, BR-05, [#98](https://github.com/zugpferd-dev/zugpferd/issues/98)). The specification identifier is `specification_identifier:` and has no default; `Outgoing::BillingDocument` has a constant for each identifier the API documentation lists: `EN16931`, `XRECHNUNG_3_0`, `XRECHNUNG_3_0_EXTENSION`, `PEPPOL_BILLING_3_0`, `ZUGFERD_BASIC`, `ZUGFERD_EXTENDED`. The business process type (BT-23) is `business_process_type:`
- `Outgoing::PaymentInstructions` requires the account (BT-84) for a credit transfer, payment means code 30 or 58 (BR-61), and, in an XRechnung, the mandate reference (BT-89) for a direct debit, 49 or 59; otherwise it is a warning (PEPPOL-EN16931-R061, [#99](https://github.com/zugpferd-dev/zugpferd/issues/99))
- `Outgoing::Line` requires, in an XRechnung, a price base quantity above 0; otherwise it is a warning (PEPPOL-EN16931-R121, [#101](https://github.com/zugpferd-dev/zugpferd/issues/101))
- `Outgoing` and the writers apply each rule at the level the validator of the specification identifier (BT-24) gives it (`Zugpferd::Specification`): for the XRechnung identifiers as KoSIT's validator configuration for XRechnung sets it, for any other identifier as the CEN Schematron. A unit code outside BR-CL-23 is fatal in an EN 16931 invoice and a warning in an XRechnung. The XRechnung extension takes `XR01` to `XR03` as schemes (BR-DEX-04, BR-DEX-05, BR-DEX-07) and CVD takes `CVD` (BR-TMP-CVD-01). The rules of Peppol (PEPPOL-EN16931-R005, R040 to R042, R055, R061, R110, R111, R121) are fatal for an XRechnung and warnings otherwise; R120 is a warning everywhere. `bin/generate-specifications` writes the levels to `lib/zugpferd/specifications.rb` from KoSIT's `scenarios.xml` (release 2026-01-31) and the XRechnung Schematron, both of which `bin/setup-schemas` downloads
- `Outgoing::BillingDocument#warnings`: the rules a document breaks that its validator reports but accepts, each an `Outgoing::Finding` with its level (`:warning`, `:information`). A value with such rules returns them with `#findings`; the document decides them when it is created
- `Model::Identifier#scheme_version`, the version of the identification scheme, for the item classification identifier (BT-158-2)
- With `strict: true`, `UBL::Writer` and `CII::Writer` also refuse a code that is not in its code list of EN 16931 in the new terms: BR-CL-06 (BT-8), BR-CL-07 (BT-18-1), BR-CL-08 (BT-21), BR-CL-10 (BT-60-1), BR-CL-11 (BT-30-1, BT-47-1, BT-61-1), BR-CL-13 (BT-158-1), BR-CL-14 (BT-69), BR-CL-15 (BT-159), BR-CL-21 (BT-157-1), BR-CL-26 (BT-71-1). `bin/generate-code-lists` takes the UBL list of BR-CL-08 from the model Schematron of UBL, which checks it as part of `cbc:Note`

### Changed

**Breaking:** the models convert every date attribute to a `Date` when it is assigned: in the constructor and through a writer, for the mandatory and the optional ones.

- **Breaking:** a `String` (read as `xsd:date`: `YYYY-MM-DD` with an optional time zone), a `Time`, a `DateTime`, a `Date` subclass, or an object responding to `#to_date` is held as a `Date` (its calendar day in its own time zone). Before, the model kept it as it was
- **Breaking:** a value that is not a valid date (such as `"15.06.2024"`, `"20240615"`, or an `Integer`) raises `ArgumentError` where it is assigned, as does `nil` for `issue_date` on `Invoice`/`CreditNote` (also through a writer)
- **Breaking:** `UBL::Reader#read` and `CII::Reader#read` raise `Zugpferd::MissingValueError` for a missing issue date (BT-2). Before, they returned a model with `issue_date` `nil`

**Breaking:** `PDF::Embedder::EmbedError` and `PDF::InMemoryEmbedder::EmbedError` are removed. Rescue `Zugpferd::PDF::EmbedError`, the parent of every error the embedders raise when embedding fails; `GhostscriptNotFound` inherits from it too. A `rescue` that names a removed class raises `NameError` only when embedding fails, so search your code for `EmbedError`. A wrong argument still raises `ArgumentError`.

**Breaking:** the VAT breakdown and the document level allowances and charges need no currency of their own: without one, their amounts are in the invoice currency (BT-5), the one EN 16931 has for them. A currency a reader found is still written where the syntax has a place for it.

- **Breaking:** CII writer raises `Zugpferd::UnwritableValueError` for a VAT breakdown entry (BG-23) or a document level allowance or charge (BG-20/BG-21) whose `currency_code` is not the invoice currency (BT-5): CII has a place for the currency of the VAT totals only. Before, it wrote the amount as if it were in BT-5. Convert the amount to BT-5, or write UBL
- `TaxBreakdown.new` and `TaxSubtotal.new` no longer require `currency_code:`. Without one, the writers write the amounts in the invoice currency (BT-5)
- UBL writer writes the amounts of a document level allowance or charge (BG-20/BG-21) in its `currency_code`, if it has one, as a reader found it. Before, it wrote them in BT-5

**Breaking:** `PDF::Extractor::Result` and the `Result` of `Validation::MustangValidator`, `Validation::PdfValidator` and `Validation::SchematronValidator` are frozen value objects (`Data.define`) instead of a `Struct` with `keyword_init: true`. A missing member raises `ArgumentError`; before, it was `nil`. They no longer have setters, `[]`, `to_a` or `each` ([#81](https://github.com/zugpferd-dev/zugpferd/issues/81))

**Breaking:** the collections of the models (`line_items`, `allowance_charges`, `preceding_invoices` and `additional_documents` of a document, `TaxBreakdown#subtotals`, `LineItem#allowance_charges`) raise `ArgumentError` where anything but an Array is assigned, `nil` included. Before, the model kept any value, and the UBL and CII writers raised `NoMethodError` when they wrote the document, e.g. for `nil` or a single line without brackets ([#82](https://github.com/zugpferd-dev/zugpferd/issues/82))

**Breaking:** both writers raise `Zugpferd::UnwritableValueError` for a payment card holder name (BT-88) without the payment card primary account number (BT-87), which EN 16931 requires in the payment card information (BG-18) ([#25](https://github.com/zugpferd-dev/zugpferd/issues/25)). Before, they left BT-88 out without notice. Add BT-87, or leave BT-88 out

**Breaking:** payment terms (BT-20) are `BillingDocument#payment_terms`. `PaymentInstructions#note` is removed. Before, the terms were the note of the payment instructions (BG-16), though BT-20 belongs to the invoice, as the due date (BT-9) does. Replace `payment_instructions.note` with `payment_terms` on the document

**Breaking:** `zugferd.ps`, which `PDF::Embedder` and `PDF::InMemoryEmbedder` run, is no longer part of the gem. It belongs to Ghostscript and comes under Ghostscript's licence (AGPL). Both take `zugferd_ps_path:` in `new`, by default from `Zugpferd.configure` (see Added); a path given either way is used as it is. Without one they use Ghostscript's own copy on its search path, as Homebrew's Ghostscript installs it, looked up once per process. Debian's and Ubuntu's Ghostscript has no `zugferd.ps`: there set the path to one of your choice (zugpferd is tested with Ghostscript 10.08.1's). If none is found, `embed` raises `Zugpferd::PDF::EmbedError` and names the ways out. `PDF::IncrementalEmbedder` needs no `zugferd.ps`. `bin/setup-schemas` downloads it for the tests only, from Ghostscript 10.08.1 instead of the master branch, and checks its SHA-256

**Breaking:** each business group of seller and buyer has a class of its own, with the business terms EN 16931 knows for it ([#68](https://github.com/zugpferd-dev/zugpferd/issues/68)).

- **Breaking:** `Model::TradeParty` is removed. Use `Model::Seller` (BG-4) for `seller` and `Model::Buyer` (BG-7) for `buyer`
- **Breaking:** `Model::PostalAddress` is removed. Use `Model::SellerAddress` (BG-5), `Model::BuyerAddress` (BG-8) and `Model::DeliverToAddress` (BG-15, `deliver_to_address`). Their attributes are those of `PostalAddress`
- **Breaking:** `Model::Contact` is removed. Use `Model::SellerContact` (BG-6) and `Model::BuyerContact` (BG-9). Their attributes are those of `Contact`
- **Breaking:** `TradeParty#identifier`, a String, is removed. `Seller#identifiers` holds the seller identifiers (BT-29) as an Array of `Model::Identifier`, each with `value` and its `scheme` (BT-29-1); `Buyer#identifier` holds the buyer identifier (BT-46) as one `Model::Identifier` with its scheme (BT-46-1). `Seller#identifiers` raises `ArgumentError` for anything but an Array, as the other collections do
- **Breaking:** `TradeParty#electronic_address_scheme` is removed. `electronic_address` of `Seller` (BT-34) and `Buyer` (BT-49) is a `Model::Identifier`, its `scheme` the electronic address scheme (BT-34-1, BT-49-1). Replace `electronic_address = "x@example.com"` and `electronic_address_scheme = "EM"` with `electronic_address = Model::Identifier.new(value: "x@example.com", scheme: "EM")`
- **Breaking:** `Buyer` has no `legal_form` and no `tax_registration_identifier`: EN 16931 knows the additional legal information (BT-33) and the tax registration identifier (BT-32) for the seller only. The readers pass over them on the buyer, as before
- **Breaking:** UBL writer raises `Zugpferd::UnwritableValueError` for a seller identifier (BT-29) with the scheme `SEPA`: UBL writes the bank assigned creditor identifier (BT-90) there, and a recipient would read it as such. Set the creditor identifier as `creditor_reference_id` of the direct debit (BG-19), or write CII
- UBL and CII readers and writers read and write every seller identifier (BT-29) with its scheme. CII writes one without a scheme as `ram:ID`, one with a scheme as `ram:GlobalID`, every `ram:ID` first, as the schema demands. Before, they read and wrote one identifier, without its scheme
- UBL and CII readers read the first of several buyer identifiers (BT-46). EN 16931 allows one, the schemas of both syntaxes more

`PDF::Extractor#extract` takes the attachment that `fx:DocumentFileName` in the XMP metadata names when more than one attachment has an invoice file name, e.g. a `factur-x.xml` next to a ZUGFeRD 1.0 `ZUGFeRD-invoice.xml`. Before, it raised `AmbiguousInvoice`. It still does when the metadata is missing, has no `fx:DocumentFileName`, or does not name exactly one of them ([#37](https://github.com/zugpferd-dev/zugpferd/issues/37))

**Breaking:** `UBL::Writer` and `CII::Writer` always refuse the amounts with more than two decimals and the codes outside their code list that the validator of the specification identifier (BT-24) rejects, see `Zugpferd::Specification`, as `strict: true` did; the option `strict:` is removed, and `Writer.new(strict: ...)` raises `ArgumentError`. There is no way to write such a document, also not one a reader returned: correct the model first. A code is checked as it is written, without the control characters the writer removes; before, strict mode refused e.g. a unit code `"C\u000262"` that is written as `C62`. The writers and `Outgoing` read codes the same way (`Zugpferd::CodeList`)

**Breaking:** the models hold the business groups of the terms the readers read now, one class per group as since [#68](https://github.com/zugpferd-dev/zugpferd/issues/68).

- **Breaking:** `BillingDocument#note`, a String, is removed. `BillingDocument#notes` holds every invoice note (BG-1) as an Array of `Model::InvoiceNote`, each with its `content` (BT-22) and `subject_code` (BT-21). Before, the readers kept the first note and dropped the others. Replace `note = "x"` with `notes << Model::InvoiceNote.new(content: "x")` ([#105](https://github.com/zugpferd-dev/zugpferd/issues/105))
- **Breaking:** `BillingDocument#delivery_date`, `#deliver_to_address`, `#invoicing_period_start_date` and `#invoicing_period_end_date` are removed. `BillingDocument#delivery` holds the delivery information (BG-13) as a `Model::Delivery`, with `actual_delivery_date` (BT-72), `party_name` (BT-70), `location_identifier` (BT-71), `deliver_to_address` (BG-15) and `invoicing_period` (BG-14), a `Model::InvoicingPeriod` with `start_date` (BT-73) and `end_date` (BT-74). EN 16931 has the invoicing period as a subgroup of BG-13 ([#106](https://github.com/zugpferd-dev/zugpferd/issues/106))
- **Breaking:** `PaymentInstructions#account_id`, `#account_name` and `#payment_service_provider_id` are removed. `PaymentInstructions#credit_transfers` holds every credit transfer (BG-17) as an Array of `Model::CreditTransfer`, each with `account_id` (BT-84), `account_name` (BT-85) and `payment_service_provider_id` (BT-86). EN 16931 allows several; UBL and CII write each as a payment means of its own with the payment means code. Before, the readers kept the first and dropped the others. `Outgoing::PaymentInstructions` keeps its one account
- **Breaking:** `Outgoing::BillingDocument#note`, a String, is removed. `Outgoing::BillingDocument#notes` takes every invoice note (BG-1) as an `Outgoing::InvoiceNote` with its text (BT-22), which it requires, and its subject code (BT-21); `invoice.note(content:, subject_code:)` adds one in `build` ([#105](https://github.com/zugpferd-dev/zugpferd/issues/105))
- **Breaking:** `Item#classification_codes` is removed. `Item#classifications` holds the item classification identifiers (BT-158) as an Array of `Model::Identifier`, each with its scheme (BT-158-1) and scheme version (BT-158-2). No reader filled `classification_codes`, no writer wrote it ([#110](https://github.com/zugpferd-dev/zugpferd/issues/110))
- **Breaking:** `to_h` and `as_json` of a `Model::Identifier` have `scheme_version`
- **Breaking:** `Seller#legal_registration_id` (BT-30) and `Buyer#legal_registration_id` (BT-47) are a `Model::Identifier` with their scheme (BT-30-1, BT-47-1), as on the payee. Before, they were Strings and the scheme was lost. `Outgoing::Seller` and `Outgoing::Buyer` take a String, as before
- **Breaking:** `PaymentInstructions#card_account_id`, `#card_holder_name` and `#card_network_id` are removed. `#payment_card` holds BG-18 as a `Model::PaymentCard` with `account_id` (BT-87), `holder_name` (BT-88) and `network_id`
- **Breaking:** `PaymentInstructions#mandate_reference`, `#creditor_reference_id` and `#debited_account_id` are removed. `#direct_debit` holds BG-19 as a `Model::DirectDebit` with the same three attributes (BT-89 to BT-91). `Outgoing::PaymentInstructions` keeps its arguments
- **Breaking:** UBL writer writes the bank assigned creditor identifier (BT-90) at the payee (BG-10) where the document has one, else at the seller, as before: it belongs to the party that collects the direct debit, which under factoring is the payee. The UBL reader reads it at either ([#92](https://github.com/zugpferd-dev/zugpferd/issues/92))
- **Breaking:** UBL writer raises `Zugpferd::UnwritableValueError` for a payee identifier (BT-60) with the scheme `SEPA`, as for a seller identifier
- **Breaking:** CII writer raises `Zugpferd::UnwritableValueError` for the value added tax point date (BT-7) or its code (BT-8) without a VAT breakdown entry (BG-23), where CII has its only place for them, and for an item price discount (BT-147) without the gross price (BT-148), within which CII writes it

### Fixed

- CII reader reads a payment account identifier (BT-84) in `ram:ProprietaryID`, the element for an account that is no IBAN. Before, it was missing in the model, and writing the invoice again raised `UnwritableValueError` if it had an account name (BT-85) or a payment service provider identifier (BT-86)
- CII writer writes a payment account identifier (BT-84) that does not have the form of an IBAN as `ram:ProprietaryID`. Before, it wrote every account as `ram:IBANID`
- UBL and CII writers write the VAT amounts (BT-110, BT-116, BT-117) of a breakdown without a currency of its own in the invoice currency (BT-5). Before, `TaxBreakdown` and `TaxSubtotal` required one, and an invoice whose `currency_code` changed after its breakdown was built kept its VAT in the old currency, which fails BR-CO-15
- All PDF embedders write the International Color Consortium's `sRGB2014.icc` into the output intent instead of Ghostscript's `default_rgb.icc`, which is AGPL-licensed. The profile ships with the gem, so `bin/setup-schemas` no longer downloads it, and a Gemfile pointing at a git ref works with `IncrementalEmbedder`
- UBL and CII readers and writers read and write the payment terms (BT-20) of an invoice without payment instructions (BG-16). Before, the readers lost them and the writers had no place for them
- UBL writer writes the debited account identifier (BT-91) without the mandate reference identifier (BT-89), in a `cac:PaymentMandate` without `cbc:ID` ([#25](https://github.com/zugpferd-dev/zugpferd/issues/25)). Before, it wrote BT-91 only together with BT-89 and dropped it without notice otherwise. CII already wrote it

## [0.15.0] - 2026-12-28

### Added

- Payment service provider identifier (BT-86), such as the BIC, in data model, UBL and CII readers/writers
- Allowances (BG-27) and charges (BG-28) of an invoice line (`LineItem#allowance_charges`, `Model::LineAllowanceCharge`) with amount (BT-136/BT-141), base amount (BT-137/BT-142), percentage (BT-138/BT-143), reason (BT-139/BT-144) and reason code (BT-140/BT-145) in data model, UBL and CII readers/writers. Before, the readers dropped them, so a line of 10 x 100.00 with a total of 900.00 had no explanation. The readers check them like those of the document: an invalid amount or charge indicator raises `Zugpferd::InvalidValueError`, a missing one `Zugpferd::MissingValueError`
- `PDF::Embedder#embed` takes `xml_modified_at:`, a `Time`, for the modification date (`ModDate`) of the embedded XML. Default: the time of embedding
- `PDF::InMemoryEmbedder#embed(pdf:, xml:, version:, conformance_level:, xml_modified_at:)` embeds XML into a PDF given as a String or IO and returns the PDF/A-3 as a binary String, e.g. for Prawn's `render` and Rails' `send_data`. It writes no temporary files: it passes XML and PDF to Ghostscript on stdin and reads the result from stdout. Ghostscript is still required ([#45](https://github.com/AlexZeitler/zugpferd/issues/45))

### Changed

**Breaking:** the writers raise `Zugpferd::UnwritableValueError`, a `Zugpferd::Error`, and write no XML in three cases where they left a value out without notice ([#25](https://github.com/AlexZeitler/zugpferd/issues/25)). The message names the value, the limit and the ways out, and `business_term`, `syntax`, `limit` and `ways_out` hold them as attributes. This also affects reading one format and writing the other.

- **Breaking:** CII writer, for more than one preceding invoice (BG-3). Before, it wrote only the first. Keep one and name the others in the note (BT-22), or write UBL
- **Breaking:** UBL writer, for the due date (BT-9) of a credit note without payment instructions (BG-16). Add them with a payment means code (BT-81), or write CII
- **Breaking:** both writers, for a payment account name (BT-85) or payment service provider identifier (BT-86) without the payment account identifier (BT-84). Add BT-84, or leave the two out

**Breaking:** the models convert every amount, price, quantity and percentage to a `BigDecimal` when it is assigned: in the constructor and through a writer, for the mandatory and the optional ones. Before, only the constructor converted, and only the mandatory ones. The four entries marked as breaking are what a caller may notice.

- **Breaking:** a Float or a String assigned through a writer is held as a `BigDecimal`. Before, the model kept it as it was. A Float is taken with the 15 significant digits it is exact to: `0.1 + 0.2` is `0.3`, before `0.30000000000000004`
- **Breaking:** a value that is no decimal raises `ArgumentError` where it is assigned, e.g. `"abc"` as prepaid amount. Before, a writer and an optional attribute kept it, and it went into the XML as it was
- **Breaking:** a String that `Kernel#BigDecimal` reads loosely raises `ArgumentError`, also in the constructor: `"1_000"`, `"1d2"`, and one with an exponent such as `"1.0e-05"`. A String is read as the readers read the text of an element: digits with a point, at most 30 of them
- **Breaking:** `nil` raises `ArgumentError` for a mandatory attribute, also through a writer. Before, a writer kept it
- UBL and CII writers write a Float such as `19.0` as `19`, as they write a `BigDecimal`. Before, they wrote `19.0`
- UBL and CII writers raise `ArgumentError` for NaN and infinity, for a Float and a `BigDecimal` alike. Before, they wrote `NaN` or `Infinity`

### Fixed

- UBL and CII writers no longer write a number in scientific notation such as `1.0e-05`, which is no `xsd:decimal`. A Float is written with the 15 significant digits it is exact to
- UBL and CII writers write texts and attributes that hold a character XML does not allow. A vertical tab and a form feed, the line and page break of Word, are written as a line feed; every other such character is removed, e.g. a null byte. Before, the output was not well-formed, and a null byte raised `ArgumentError: string contains null byte`
- UBL and CII writers name the element in the `ArgumentError` for a text that is no valid UTF-8, e.g. `Cannot write Note: its text is no valid UTF-8`. Before, the message was `invalid byte sequence in UTF-8`
- UBL writer writes a `Time` or `DateTime` given as a date as `YYYY-MM-DD`. Before, e.g. `issue_date: Time.now` came out as `2024-06-15 12:00:00 +0200`, which is no `xsd:date`
- `PDF::Embedder#embed` writes a real modification date (`ModDate`) for the embedded XML. Before, every PDF said `D:20130121081433+01'00'`
- `bin/setup-schemas` checks out the XRechnung test suite at release `v2026-08-31` instead of its newest commit, whose test cases moved to `src/3/test`
- `PDF::Embedder` writes the XMP Version `1.0` for Factur-X XRECHNUNG and `2p0` for ZUGFeRD 2.0 XRECHNUNG, as Mustangproject does. Since 0.3.0 it wrote `1p2`, as zugferd.ps does. Mustangproject rejects `1p2`; Factur-X 1.07.2 says the version SHOULD be `1.0` (BR-HYBRID-10)
- `PDF::Embedder` writes `/AFRelationship /Data` for MINIMUM and BASIC WL, as Factur-X 1.07.2 (6.2.2) requires. Since 0.3.0 it wrote `/Alternative` for every profile
- `Validation::MustangValidator#validate` returns `valid: false` for a PDF that is no valid PDF/A. The 0.3.0 entry calls it "full ZUGFeRD validation", but it followed Mustangproject's exit code, which follows the XML alone, so an invalid PDF/A passed

## [0.14.0] - 2026-12-17

### Added

- `UBL::Reader#read` and `CII::Reader#read` accept a `Nokogiri::XML::Document`. The reader uses `document.root` as it is, without parsing again or changing the document, so a caller can parse once with its own options (e.g. `HUGE` for an embedded attachment above 10 MB, which the default limits of libxml2 reject) and validate the same document. A document without a root element and an HTML document (`Nokogiri::HTML4::Document`, `Nokogiri::HTML5::Document`) raise `ArgumentError`. Any other input, such as a String, an open file or the `Pathname` of a file, is handed to Nokogiri and read as before; the gem does not switch on `HUGE` by itself
- `Zugpferd::ConflictingValueError`, a `Zugpferd::Error`, for one business term that is at two places of the XML with values that contradict each other. It has `business_term` and `values`, the place and raw value of each

### Changed

- CII reader raises `Zugpferd::ConflictingValueError` if the net and the gross price of a line both carry a base quantity and the two differ as decimals (BT-149), or both carry a unit code and the codes differ (BT-150). Before, it read the net price and ignored the gross price. `1` and `1.0000` are equal; a unit code at one price only is no conflict
- CII reader raises `Zugpferd::InvalidValueError` for an invalid base quantity at the gross price, also next to a valid one at the net price. Before, it did not read the gross price

### Fixed

- CII reader reads the item price base quantity (BT-149) and its unit code (BT-150) at the gross price (`GrossPriceProductTradePrice`) if the net price has none. EN 16931 has one base quantity for both prices, CII a place at each, and the KoSIT test suite uses both. Before, the base quantity stayed empty, so a price per 10 units looked like a price per unit

## [0.13.0] - 2026-12-14

### Added

- Additional supporting documents (BG-24, `Model::AdditionalDocument`, `BillingDocument#additional_documents`) with reference (BT-122), description (BT-123), external URI (BT-124) and embedded attachment (BT-125, MIME code BT-125-1, filename BT-125-2) in data model, UBL and CII readers/writers. UBL writes `cac:AdditionalDocumentReference` (excluding type codes `50` and `130` on read), CII writes `ram:AdditionalReferencedDocument` with type code `916`. Both readers decode BT-125 strictly as `xsd:base64Binary` and raise `Zugpferd::InvalidValueError` on invalid values

### Removed

- Rake task `test:conformance`, its test file did not exist

## [0.12.0] - 2026-12-04

### Added

- Invoice line object identifier (BT-128) with scheme (BT-128-1) in data model, UBL and CII readers/writers. UBL writes it as `cac:DocumentReference` with document type code `130` and the scheme as `schemeID`, CII as `ram:AdditionalReferencedDocument` with type code `130` and the scheme as `ram:ReferenceTypeCode`

## [0.11.0] - 2026-12-02

### Added

- VAT accounting currency (BT-6, `tax_currency_code`) and invoice total VAT amount in that currency (BT-111, `TaxBreakdown#tax_amount_in_tax_currency`) in data model, UBL and CII readers/writers
- Address line 2 (BT-36/BT-51/BT-76, `additional_street_name`), address line 3 (BT-162/BT-163/BT-165, `address_line_3`) and country subdivision (BT-39/BT-54/BT-79, `country_subdivision`) in `PostalAddress`, UBL and CII readers/writers, for seller, buyer and deliver to address. Before, the readers dropped them, so an address that needs them looked incomplete

### Changed

**Breaking:** the readers return a different class for some type codes where they returned a `Model::Invoice`: the UBL reader a `Model::CorrectedInvoice`, `Model::SelfBilledInvoice`, `Model::PartialInvoice` or `Model::PrepaymentInvoice` for an `<Invoice>` with 384, 389, 326 or 386, and both readers a `Model::CreditNote` for the credit note codes other than 381 (in UBL for an `<Invoice>` with such a code). These classes do not inherit from `Model::Invoice`, so `is_a?(Model::Invoice)` or `when Model::Invoice` no longer matches them: check `Model::BillingDocument`, the specific class, or `type_code`. A `<CreditNote>` in UBL is read as before.

- UBL and CII readers read every credit note type code that EN 16931 allows (81, 83, 261, 262, 296, 308, 381, 396, 420, 458, 532) as `Model::CreditNote`. Before, only 381 was a credit note in CII; the others gave a `Model::Invoice`
- UBL reader takes the model class of an `<Invoice>` from the type code, as the CII reader does. An `<Invoice>` with type code 384 is now a `Model::CorrectedInvoice` instead of a `Model::Invoice`, likewise for 389, 326 and 386. A `<CreditNote>` is still a `Model::CreditNote`
- `Zugpferd::Model::DocumentTypes` holds the mapping of type codes to model classes. `Zugpferd::CII::Reader::TYPE_CODE_MAP` refers to it

### Fixed

- UBL and CII readers take the invoice total VAT amount (BT-110) by its currency. With a VAT accounting currency (BT-6), an invoice has a second total (BT-111), and the order of the two is not fixed. Before, the readers took the first one, so BT-111 could be read as BT-110; the CII reader then also gave the VAT breakdown the currency of BT-6. A CII invoice that has only BT-111 is now handled as one without BT-110. A UBL invoice that has only BT-111 now raises `Zugpferd::MissingValueError` for BT-110
- UBL writer writes a credit note with a type code other than 381, such as 396, as `<CreditNote>`. Before, it wrote an `<Invoice>` with that code, which violates BR-CL-01

## [0.10.0] - 2026-12-02

### Changed

**Breaking:** the UBL and CII readers now reject values they used to read or guess, and raise their own errors. Callers that rescue `ArgumentError` (decimals, missing amounts) or `Date::Error` (dates) around `read` no longer catch them: rescue `Zugpferd::InvalidValueError` and `Zugpferd::MissingValueError`, or `Zugpferd::Error`. Valid documents are read as before.

- UBL and CII readers read decimals only in the notation of `xsd:decimal`, with at most 30 digits. Before, they accepted everything `Kernel#BigDecimal` accepts: `1e3` and `1_000` were read as 1000, `NaN` and `Infinity` passed, and an exponent such as `1e2000000000` gave a number whose string form needs gigabytes. Such values now raise `Zugpferd::InvalidValueError`, which names the business term. This applies to every decimal, including the mandatory amounts (BT-106, BT-109, BT-110, BT-112, BT-115, BT-116, BT-117, BT-129, BT-131, BT-146, BT-92/BT-99), which the readers used to hand to the model classes as text
- UBL reader reads dates only as `xsd:date` (`YYYY-MM-DD`, optionally with a time zone). Before, it used `Date.parse`, which guessed: `10` became the 10th of the current month, `Monday` the last Monday, `04.04.2016` and `20160404` the 4 April 2016. Such values and days that do not exist, such as `2016-02-30`, now raise `Zugpferd::InvalidValueError`
- CII reader reads dates only in format 102 as exactly eight digits. Before, `Date.strptime` read `2016044` and `20160404abc` as 4 April 2016. A `format` attribute other than `102` now raises `Zugpferd::InvalidValueError` as well; a missing one is still read as 102
- UBL and CII readers read the charge indicator of document level allowances and charges as `xsd:boolean`: `true` or `1` is a charge, `false` or `0` an allowance. Before, only the exact text `true` was a charge, so a charge written as `1` or with whitespace around `true` was read as an allowance. Any other value now raises `Zugpferd::InvalidValueError`, a missing indicator `Zugpferd::MissingValueError`, both with `BG-20/BG-21` as `business_term`
- UBL and CII readers read dates in the Gregorian calendar throughout, as XML defines them, and reject the year 0000. Before, days before 15 October 1582 were read in the Julian calendar and 5 to 14 October 1582 were rejected. The dates read have `Date::GREGORIAN` as their start; they compare equal to dates built with `Date.new`
- UBL and CII readers reject a decimal, date or charge indicator whose element has child elements with `Zugpferd::InvalidValueError`. Before, the text of all descendants was joined, so `1<x>2</x>3` was read as 123
- UBL and CII readers raise `Zugpferd::MissingValueError` when a mandatory amount or quantity is missing: BT-106, BT-109, BT-112, BT-115, BT-116, BT-117, BT-129, BT-131, BT-146, BT-92/BT-99, and BT-110 in UBL. Before, the model classes raised `ArgumentError: invalid value for BigDecimal(): ""`, which did not name the business term. A CII invoice without BT-110 is handled as before; its `MissingTaxTotalError` is now a `MissingValueError` and names BT-110 as `business_term`

## [0.9.1] - 2026-11-24

### Fixed

- `Zugpferd::Validation::PdfValidator` reads the response of veraPDF 1.30. `validationResult` is a list there, and the failed rules are under `details.ruleSummaries`. It no longer raises a `TypeError`, and it lists the failed rules. `available?` also returns `false` when the connection opens and then breaks
- `Zugpferd::PDF::Embedder` produces PDF/A-3 compliant output with Ghostscript before 10.04.0. The Catalog lacked the Associated Files array `/AF`, and veraPDF and Mustangproject rejected the PDF under ISO 19005-3, clause 6.8. The gem now sets `/AF` itself for these versions

## [0.9.0] - 2026-11-20

### Added

- Payment account name (BT-85) in data model, UBL and CII readers/writers
- Project reference (BT-11) in data model, UBL and CII readers/writers. UBL credit notes carry it as `cac:AdditionalDocumentReference` with document type code `50`, CII writes the mandatory `ram:Name` as "Project reference"
- Contract reference (BT-12) and sales order reference (BT-14) in data model, UBL and CII readers/writers. Because UBL requires `cac:OrderReference/cbc:ID`, the UBL writer writes `NA` there when only the sales order reference is set, and the UBL reader returns a purchase order reference (BT-13) of `NA` as `nil`
- Buyer accounting reference (BT-19) in data model, UBL (`cbc:AccountingCost`) and CII (`ram:ReceivableSpecifiedTradeAccountingAccount`) readers/writers
- `Zugpferd::PDF::Extractor` reads the embedded invoice XML from a ZUGFeRD / Factur-X / XRechnung PDF and hands it to the CII or UBL reader. It needs the `pdf-reader` gem, which is not a runtime dependency. The decompressed attachment size and the name tree depth are limited

### Fixed

- `Zugpferd::Validation::SchemaValidator` loads the XSD schemas without `Dir.chdir`. It no longer changes the working directory of the whole process, and it no longer raises a `RuntimeError` when another thread is inside a `Dir.chdir` block

## [0.8.0] - 2026-11-10

### Added

- Deliver to address (BG-15) with street (BT-75), city (BT-77), post code (BT-78) and country code (BT-80) in data model, UBL and CII readers/writers

## [0.7.0] - 2026-11-05

### Added

- Seller tax registration identifier (BT-32) in data model, UBL and CII readers/writers. It is written and read for the seller only

### Changed

- UBL and CII readers/writers: write and read the seller additional legal information (BT-33, `legal_form`) for the seller only. A buyer value is no longer written, and the readers return `nil` for it on the buyer

## [0.6.0] - 2026-11-04

### Added

- Purchase order reference (BT-13) in data model, UBL and CII readers/writers
- Preceding invoice reference (BG-3) with number (BT-25) and issue date (BT-26) in data model, UBL and CII readers/writers. CII carries only the first reference
- Item price base quantity (BT-149) and its unit code (BT-150) in UBL and CII readers/writers. `Price#base_quantity` existed before but was never read or written

### Fixed

- UBL writer: write the payment due date (BT-9) of credit notes as `cac:PaymentMeans/cbc:PaymentDueDate` instead of `cbc:DueDate`, which CreditNote-2 does not allow. Without payment instructions (BG-16) the due date is not written
- Docs: label `PaymentInstructions#note` as payment terms (BT-20) instead of BT-82

### Changed

- UBL reader: read the payment due date (BT-9) of credit notes from `cac:PaymentMeans/cbc:PaymentDueDate`. A `cbc:DueDate` in a credit note is no longer read

## [0.5.1] - 2026-11-03

### Fixed

- CII reader: read invoices without VAT that omit the invoice total VAT amount (BT-110) instead of raising an `ArgumentError`. The amount is set to `0`, so the writers output it

### Changed

- CII reader: raise `Zugpferd::CII::Reader::MissingTaxTotalError` when BT-110 is missing and the VAT breakdown (BG-23) is empty or does not sum to 0

## [0.5.0] - 2026-11-02

### Added

- Invoice line period (BG-26) with start date (BT-134) and end date (BT-135) in data model, UBL and CII readers/writers

### Changed

- Relax the `bigdecimal` dependency from `~> 3.1` to `>= 3.1` to allow version 4 and later

## [0.4.0] - 2026-11-02

### Added

- Invoicing period (BG-14) with start date (BT-73) and end date (BT-74) in data model, UBL and CII readers/writers

## [0.3.5] - 2026-10-20

### Fixed

- CII writer: write `RoundingAmount` (BT-114) before `GrandTotalAmount` as required by the CII D16B XSD

### Changed

- `vendor/schemas/` is no longer tracked in git; run `bin/setup-schemas` after cloning

## [0.3.4] - 2026-02-19

### Fixed

- `bin/setup-schemas`: use `$(pwd)/vendor` instead of path relative to script location
- `bin/setup-schemas`: fix UBL ZIP extraction path (`xsd/*` instead of `os-UBL-2.1/xsd/*`)
- `bin/setup-schemas`: download CII D16B XSD from GitHub release asset (unece.org blocked by Cloudflare)
- `bin/setup-schemas`: flatten deeply nested CII XSD files after extraction
- `bin/setup-schemas`: fix XRechnung Schematron release tag (`v2.5.0` instead of `release-2.5.0`)

## [0.3.3] - 2026-02-19

### Fixed

- Set browser User-Agent on all curl requests in `bin/setup-schemas` to avoid throttling

## [0.3.2] - 2026-02-19

### Fixed

- Remove `spec.executables` — `bin/setup-schemas` is a project-local bash script, not a gem executable

## [0.3.1] - 2026-02-19

### Added

- `bin/setup-schemas` is now included in the gem as an executable

### Fixed

- Missing `require "zugpferd/validation"` in Rakefile `validate` task

## [0.3.0] - 2026-02-15

### Added

- PDF/A-3 embedding via Ghostscript (`Zugpferd::PDF::Embedder`) — create ZUGFeRD / Factur-X hybrid invoices
- Support for ZUGFeRD versions 1.0, 2.0 and 2.1 with all conformance levels
- XSD and Schematron validation included in gem (`require "zugpferd/validation"`) — optional, requires Java + Saxon
- Actual delivery date (BT-72) support in data model, UBL and CII readers/writers
- veraPDF validation wrapper (`Zugpferd::Validation::PdfValidator`) for PDF/A-3 compliance checks
- Mustangproject validation wrapper (`Zugpferd::Validation::MustangValidator`) for full ZUGFeRD validation
- Docker setup for veraPDF (REST API) and Mustangproject (CLI)
- `bin/setup-schemas` downloads Saxon HE, XSD schemas, CEN/XRechnung Schematron, `zugferd.ps` and `default_rgb.icc`

## [0.2.0] - 2026-02-15

### Added

- `BillingDocument` module with shared attributes and initialization logic
- Dedicated classes for each document type:
  - `Model::CreditNote` (type code 381)
  - `Model::CorrectedInvoice` (type code 384)
  - `Model::SelfBilledInvoice` (type code 389)
  - `Model::PartialInvoice` (type code 326)
  - `Model::PrepaymentInvoice` (type code 386)

### Changed

- `Model::Invoice` now includes `BillingDocument` instead of defining attributes directly
- UBL Reader returns `Model::CreditNote` for Credit Note documents
- CII Reader maps type codes to the appropriate model class
- Writer parameter renamed from `invoice` to `document`

### Breaking

- UBL Reader now returns `Model::CreditNote` (instead of `Model::Invoice`) for type code 381
- CII Reader returns type-specific classes based on the document's type code

## [0.1.0] - 2026-02-14

### Added

- Syntax-agnostic EN 16931 data model with all mandatory and common optional fields
- UBL 2.1 Reader and Writer (Invoice and Credit Note)
- UN/CEFACT CII Reader and Writer
- Document-level allowances and charges (BG-20/BG-21)
- XRechnung CIUS support (BT-10, BT-34/BT-49 electronic addresses)
- Payment types: credit transfer, direct debit, payment card
- VitePress documentation site
