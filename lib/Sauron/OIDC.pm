package Sauron::OIDC;
use Mojo::Base 'Mojolicious';

sub startup {
    my $self = shift;

    $self->plugin('Config', {file => 'sauron-oidc.conf'});
    $self->secrets($self->config('secrets') // ['change-me']);

    my $cfg = $self->config('oidc');
    $self->plugin('OAuth2', {
        providers => {
            oidc => {
                key            => $cfg->{client_id},
                secret         => $cfg->{client_secret},
                well_known_url => $cfg->{discover_url},
                scope          => $cfg->{scope},
            },
        },
    });

    $self->_validate_oidc_config();

    $self->sessions->default_expiration(3600);

    my $r = $self->routes;
    $r->get('/' => sub { shift->redirect_to('/api/health') });
    $r->get('/api/health',      \&health);
    $r->get('/auth/login',      \&login);
    $r->get('/auth/callback',   \&callback);
    $r->get('/auth/logout',     \&logout);

    my $api = $r->under('/api', \&require_auth);
    $api->get('/profile', \&profile);
}

sub _validate_oidc_config {
    my $self = shift;
    my $p = $self->oauth2->providers->{oidc};
    my @missing;
    push @missing, 'authorize_url (discover_url reachable?)' unless $p->{authorize_url};
    push @missing, 'token_url (discover_url reachable?)'      unless $p->{token_url};
    die "Missing OIDC config: @{[join ', ', @missing]}\n" if @missing;
}

sub health { shift->render(json => {status => 'ok'}) }

sub login {
    my $self = shift;
    my $state = _random();
    $self->session(oauth2_state => $state);
    $self->redirect_to($self->oauth2->auth_url('oidc', {
        state           => $state,
        redirect_uri    => $self->config('oidc')->{redirect_uri},
        authorize_query  => {response_type => 'code'},
    }));
}

sub callback {
    my $self = shift;

    if (my $err = $self->param('error')) {
        return $self->render(json => {error => $err, description => $self->param('error_description') // ''}, status => 400);
    }

    my $state = $self->param('state') // '';
    unless ($state eq ($self->session('oauth2_state') // '')) {
        return $self->render(json => {error => 'invalid_state'}, status => 403);
    }

    $self->oauth2->get_token_p('oidc', {
        redirect_uri => $self->config('oidc')->{redirect_uri},
    })->then(sub {
        my $res = shift;
        unless ($res) {
            return $self->render(json => {error => 'no_token'}, status => 500);
        }

        my $user = {};
        if (my $url = $self->oauth2->providers->{oidc}{userinfo_url}) {
            $user = eval { $self->ua->get($url, {Authorization => "Bearer $res->{access_token}"})->result->json } // {};
        } elsif ($res->{id_token}) {
            my $claims = eval { $self->oauth2->jwt_decode('oidc', data => $res->{id_token}) } // {};
            $user = $claims if ref $user eq 'HASH' && !keys %$user;
        }

        $self->session(authenticated => 1);
        $self->session(access_token  => $res->{access_token});
        $self->session(user          => {
            sub   => $user->{sub},
            email => $user->{email},
            name  => $user->{name},
        });
        $self->redirect_to('/api/profile');
    })->catch(sub {
        my $err = shift;
        $self->render(json => {error => 'token_failed', description => "$err"}, status => 500);
    });
}

sub logout {
    my $self = shift;
    $self->session(expires => 1);

    my $p = $self->oauth2->providers->{oidc};
    if (my $url = $p->{end_session_url}) {
        $self->redirect_to(Mojo::URL->new($url)->query(
            client_id                => $p->{key},
            post_logout_redirect_uri => $self->url_for('/')->to_abs->to_string,
        ));
    } else {
        $self->redirect_to('/');
    }
}

sub require_auth {
    my $self = shift;
    return 1 if $self->session('authenticated');
    $self->render(json => {error => 'unauthorized'}, status => 401);
    return undef;
}

sub profile {
    my $self = shift;
    $self->render(json => {user => $self->session('user')});
}

sub _random {
    my $s = Digest::SHA::sha256_base64(time . $$ . rand . {});
    $s =~ tr[+/][-_];
    $s =~ s/=//g;
    return substr($s, 0, 32);
}

1;