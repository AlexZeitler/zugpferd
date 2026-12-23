# The PDF producers for test/fixtures/pdf/producers. Only needed to make
# those fixtures again:
#
#   docker compose run --rm pdf-producers
FROM ruby:3.3-slim-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
  chromium libreoffice-writer-nogui poppler-utils ghostscript qpdf fonts-liberation2 \
  && rm -rf /var/lib/apt/lists/*

RUN gem install prawn -v 2.5.0 --no-document

WORKDIR /app

CMD ["ruby", "test/fixtures/pdf/producers/generate.rb"]
