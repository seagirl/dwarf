use Dwarf::Pragma;
use Dwarf::Data::Validator;
use Test::More 0.88;

subtest "validate" => sub {
	my $results = Dwarf::Data::Validator->validate(
		{
			integer  => 'Int',
			string   => 'Str',
			optional => 'Int?',
			default  => 'Int? = 3',
			hashref  => { isa => 'Str' },
			nested   => {
				isa   => 'HashRef',
				rules => {
					id   => 'Int',
					name => 'Str'
				}
			},
			array_of_hash => {
				isa   => 'ArrayRef[HashRef]',
				rules => {
					id   => 'Int',
					name => 'Str',
					desc => 'Str?',
				}
			},
		},
		{
			integer  => 100,
			string   => 'hoge',
			optional => undef,
			default  => undef,
			hashref  => 'fuga',
			nested   => {
				id   => 1,
				name => 'hoge',
			},
			array_of_hash => [
				{
					id   => 1,
					name => 'hoge',
					desc => 'aaa',
				},
				{
					id   => 2,
					name => 'fuga',
					desc => undef,
				},
			],
		}
	);

	my $args = $results->[0];

	is $args->{integer}, 100, 'integer value';
	is $args->{string}, 'hoge', 'string value';
	ok !$args->{optional}, 'optional value';
	is $args->{default}, 3, 'optional value with default value';
	is $args->{hashref}, 'fuga', 'hash value';
	is_deeply $args->{nested}, { id => 1, name => 'hoge' }, 'nested value';
	is_deeply $args->{array_of_hash}, [{ id => 1, name => 'hoge', desc => 'aaa' }, { id => 2, name => 'fuga', desc => undef }], 'array_of_hash value';
};

subtest 'convert_valueobject' => sub {
	my $res = {
		"addresses" => [
			{
				"address1" => "\u6e0b\u8c37\u533a",
				"address2" => "1-1",
				"address3" => "",
				"firstname" => "\u5353\u4fdd",
				"firstname_kana" => "\u30bf\u30af\u30db",
				"id" => 278,
				"lastname" => "\u5409\u6d25",
				"lastname_kana" => "\u30e8\u30b7\u30c5",
				"prefecture" => {
					"id" => 13,
					"name" => "\u6771\u4eac\u90fd"
				},
				"tel" => "000",
				"zip" => "1500001"
			},
			{
				"address1" => "\u4e16\u7530\u8c37\u533a",
				"address2" => "\u91ce\u6ca2",
				"address3" => "",
				"firstname" => "\u592a\u90ce",
				"firstname_kana" => "\u30c6\u30b9\u30b3",
				"id" => 1322,
				"lastname" => "\u5409\u6d25",
				"lastname_kana" => "\u30e8\u30b7\u30c5",
				"prefecture" => {
					"id" => 13,
					"name" => "\u6771\u4eac\u90fd"
				},
				"tel" => "1234",
				"zip" => "1540003"
			}
		],
		"barcode" => "5111000000015",
		"birthday" => "1982-10-22",
		"credit_cards" => [],
		"email" => "yoshizu\@s2factory.co.jp",
		"firstname" => "\u5353\u4fdd",
		"firstname_kana" => "\u30bf\u30af\u30db",
		"gender" => 1,
		"id" => 1,
		"image_url" => "https://s2f-dev-konaka-osv.s3-ap-northeast-1.amazonaws.com/filestore/images/profile/a/aa5/aa5303bcef1c5a2dd01b01ddaffc8433/original.jpeg",
		"lastname" => "\u5409\u6d25",
		"lastname_kana" => "\u30e8\u30b7\u30c5",
		"login_with" => 2,
		"ordered_item_codes" => [
			1,
			2,
			3,
			4,
			5,
			6,
			7,
			9
		],
		"payment_types" => [
			{
				"id" => 1,
				"is_previous" => 0,
				"name" => "\u30af\u30ec\u30b8\u30c3\u30c8\u30ab\u30fc\u30c9/iD/QUICPay"
			},
			{
				"id" => 2,
				"is_previous" => 0,
				"name" => "\u9280\u884c\u632f\u8fbc"
			},
			{
				"id" => 3,
				"is_previous" => 0,
				"name" => "\u697d\u5929Pay"
			},
			{
				"id" => 4,
				"is_previous" => 0,
				"name" => "Amazon Pay"
			}
		],
		"registered_with" => 0,
		"result" => "success",
		"sns_dict" => {
			"twitter" => {
				"username" => "n0442"
			}
		},
		"subscription1" => 1,
		"subscription2" => 1,
		"tel" => "000"
	};

	my @rules = (
		'id'                 => 'Int',
			'lastname'           => 'Str',
			'firstname'          => 'Str',
			'lastname_kana'      => 'Str',
			'firstname_kana'     => 'Str',
			'email'              => 'Str',
			'addresses'          => 'ArrayRef[App::ViewModel::CustomerAddress]',
			'payment_types'      => 'ArrayRef[App::ViewModel::PaymentType]',
			'credit_cards'       => 'ArrayRef[App::ViewModel::CreditCard]',
			'sns_dict'           => 'App::ViewModel::SnsDict',
			'ordered_item_codes' => 'ArrayRef[Int]',
			'login_with'         => 'Int',
			'registered_with'    => 'Int',
			'subscription1'      => 'Bool',
			'subscription2'      => 'Bool',
			'barcode'            => 'Str',
			'birthday'           => 'Str?',
			'gender'             => 'Int?',
			'image_url'          => 'Str?',
			'tel'                => 'Str?',
	);

	eval { Dwarf::Data::Validator->validate({ @rules }, $res, { convert_valueobject => 1 }) };
	ok !$@, 'convert_valueobject';
	if ($@) {
		warn $@;
	}
};

done_testing;
