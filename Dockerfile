FROM perl:5.38-slim-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

RUN cpanm --notest \
    Mojolicious \
    Mojolicious::Plugin::OAuth2 \
    Mojo::JWT \
    CryptX \
    Digest::SHA \
    MIME::Base64 \
    LWP::UserAgent \
    JSON \
    File::Spec \
    && rm -rf /root/.cpanm

WORKDIR /app
COPY cpanfile /app/cpanfile
RUN cpanm --installdeps --notest . && rm -rf /root/.cpanm

COPY . /app

EXPOSE 3000

CMD ["hypnotoad", "-f", "script/sauron-oidc"]