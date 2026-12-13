package Dwarf::Session;
use Dwarf::Pragma;
use parent 'HTTP::Session';

use constant EXPIRES_AT_KEY => 'session_expires_at';

sub param {
	my $self = shift;
	if (@_ > 1) {
		$self->set(@_);
	}
	return $self->get($_[0]);
}

sub id      { shift->session_id(@_) }
sub dataref { shift->as_hashref(@_) }
sub refresh { shift->regenerate_session_id(@_) }

sub apply_expires {
	my ($self) = @_;
	my $store = $self->store;
	return unless $store->can('expires');

	$self->{default_expires} //= $store->expires;

	my $expires_at = $self->get(EXPIRES_AT_KEY);
	if (defined $expires_at) {
		my $remaining = $expires_at - time;
		$remaining = 0 if $remaining < 0;
		$store->expires($remaining);
	} else {
		$store->expires($self->{default_expires});
	}
}

sub finalize {
	my ($self) = @_;
	$self->apply_expires;
	$self->SUPER::finalize;
}

sub flush   {
	my ($self, ) = @_;

	$self->apply_expires;

	if ($self->is_fresh) {
		if ($self->is_changed || !$self->save_modified_session_only) {
			$self->store->insert( $self->session_id, $self->_data );
			$self->is_fresh(0);
		}
	} else {
		if ($self->is_changed) {
			$self->store->update( $self->session_id, $self->_data );
		}
	}
}

1;
