use Dwarf::Pragma;
use Test::More 0.88;
use HTTP::Session::State::Null;
use JSON;
use MIME::Base64;
use Storable qw/nfreeze/;
use Dwarf::Session;
use Dwarf::Session::Store::DBI;

package Mock::Store {
	sub new { my $class = shift; bless { expires => 3600, calls => [], @_ }, $class }
	sub expires { my $self = shift; $self->{expires} = shift if @_; $self->{expires} }
	sub select { undef }
	sub insert { my $self = shift; push @{ $self->{calls} }, ['insert', @_] }
	sub update { my $self = shift; push @{ $self->{calls} }, ['update', @_] }
	sub delete { my $self = shift; push @{ $self->{calls} }, ['delete', @_] }
	sub cleanup {}
}

package Mock::Sth {
	sub new { my $class = shift; bless { row => [@_] }, $class }
	sub execute { 1 }
	sub fetchrow_array { @{ $_[0]->{row} } }
}

package Mock::Dbh {
	sub new { my $class = shift; bless { row => [@_] }, $class }
	sub prepare { Mock::Sth->new(@{ $_[0]->{row} }) }
}

sub session {
	my $store = shift;
	Dwarf::Session->new(
		store   => $store,
		state   => HTTP::Session::State::Null->new,
		request => { env => {} },
	);
}

subtest 'apply_expires: default' => sub {
	my $store = Mock::Store->new;
	my $s = session($store);
	$s->apply_expires;
	is $store->expires, 3600, 'store expires is kept';
};

subtest 'apply_expires: session_expires_at is set' => sub {
	my $store = Mock::Store->new;
	my $s = session($store);
	$s->param(session_expires_at => time + 100);
	$s->apply_expires;
	ok $store->expires >= 99 && $store->expires <= 100, 'store expires is remaining seconds';
};

subtest 'apply_expires: session_expires_at is past' => sub {
	my $store = Mock::Store->new;
	my $s = session($store);
	$s->param(session_expires_at => time - 10);
	$s->apply_expires;
	is $store->expires, 0, 'store expires is 0';
};

subtest 'apply_expires: session_expires_at is removed' => sub {
	my $store = Mock::Store->new;
	my $s = session($store);
	$s->param(session_expires_at => time + 100);
	$s->apply_expires;
	$s->param(session_expires_at => undef);
	$s->apply_expires;
	is $store->expires, 3600, 'store expires is restored to default';
};

subtest 'flush and finalize apply expires' => sub {
	my $store = Mock::Store->new;
	my $s = session($store);
	$s->param(session_expires_at => time + 100);
	$s->flush;
	ok $store->expires <= 100, 'flush applies expires';
	is $store->{calls}->[0]->[0], 'insert', 'fresh session is inserted';

	$store->expires(3600);
	$s->param(foo => 'bar');
	$s->finalize;
	ok $store->expires <= 100, 'finalize applies expires';
	is $store->{calls}->[-1]->[0], 'update', 'changed session is updated';
};

subtest 'Store::DBI select: Storable' => sub {
	my $data = encode_base64(nfreeze({ foo => 'bar' }));
	my $store = Dwarf::Session::Store::DBI->new(dbh => Mock::Dbh->new($data, time + 100));
	is_deeply $store->select('sid'), { foo => 'bar' };
};

subtest 'Store::DBI select: JSON' => sub {
	my $data = JSON->new->utf8->encode({ foo => 'bar', name => 'あ' });
	my $store = Dwarf::Session::Store::DBI->new(dbh => Mock::Dbh->new($data, time + 100));
	is_deeply $store->select('sid'), { foo => 'bar', name => 'あ' };
};

subtest 'Store::DBI select: expired' => sub {
	my $data = JSON->new->utf8->encode({ foo => 'bar' });
	my $store = Dwarf::Session::Store::DBI->new(dbh => Mock::Dbh->new($data, time - 1));
	is $store->select('sid'), undef;
};

done_testing;
