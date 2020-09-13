package Dwarf::Data::Validator::Core;
use parent 'Data::Validator';
use Mouse;

with qw /Data::Validator::Role::NoRestricted Data::Validator::Role::AllowExtra Data::Validator::Role::NoThrow/;

no Mouse;
__PACKAGE__->meta->make_immutable;

1;