import 'package:bull_exchange/bull_exchange.dart';
import 'package:bull_exchange/src/recipients/domain/entities/account_owner_name.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/add_recipient_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/check_sinpe_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/get_account_owner_name_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/get_confidential_sepa_availability_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/get_preferred_jurisdiction_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/get_recipients_usecase.dart';
import 'package:bull_exchange/src/recipients/domain/usecases/list_cad_billers_usecase.dart';
import 'package:bull_exchange/src/recipients/presentation/recipients_bloc.dart';
import 'package:bull_exchange/src/recipients/public/recipients_management_screen.dart';
import 'package:bull_exchange/src/recipients/recipients_scope.dart';
import 'package:bull_exchange/src/recipients/ui/widgets/new_recipient_tab.dart';
import 'package:bull_exchange/src/recipients/ui/widgets/recipients_list_tab.dart';
import 'package:bull_exchange/src/settings/ui/exchange_settings_router.dart';
import 'package:bull_exchange/src/settings/ui/screens/exchange_settings_screen.dart';
import 'package:bull_ui/bull_ui.dart' show BullButton, BullTopBar;
import 'package:bull_ui/testing.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:primitives/primitives.dart';

import '../recipients/recipient_fixture.dart';

class _MockGetPreferredJurisdiction extends Mock
    implements GetPreferredJurisdictionUsecase {}

class _MockGetSepaAvailability extends Mock
    implements GetConfidentialSepaAvailabilityUsecase {}

class _MockGetAccountOwnerName extends Mock
    implements GetAccountOwnerNameUsecase {}

class _MockAddRecipient extends Mock implements AddRecipientUsecase {}

class _MockGetRecipients extends Mock implements GetRecipientsUsecase {}

class _MockCheckSinpe extends Mock implements CheckSinpeUsecase {}

class _MockListCadBillers extends Mock implements ListCadBillersUsecase {}

void main() {
  setUpAll(() {
    registerFallbackValue(GetRecipientsParams());
    registerFallbackValue(
      AddRecipientParams(
        recipientDetails: const RecipientDetailsInput(
          recipientType: RecipientType.interacEmailCad,
          email: 'fallback@example.com',
          name: 'Fallback',
          securityQuestion: 'Question',
          securityAnswer: 'Answer123',
        ),
      ),
    );
  });

  Exchange buildExchange() => exchangeForTesting(
    access: fixedAccessForTesting(
      const ExchangeAccessSignedIn(
        ExchangeSession(
          environment: ExchangeEnvironment.mainnet,
          epoch: 1,
          sessionId: 'session-1',
        ),
      ),
    ),
    getAccount: (_) async => const Ok(
      UserSummary(
        userNumber: 1,
        groups: [],
        profile: UserProfile(firstName: 'Satoshi', lastName: 'Nakamoto'),
        email: 'satoshi@example.com',
        balances: [],
        dca: UserDca(isActive: false),
        autoBuy: UserAutoBuy(
          isActive: false,
          addresses: UserAutoBuyAddresses(),
        ),
      ),
    ),
    listAnnouncements: (_) async => const Ok([]),
    chat: (
      getMessages: (_, {page, pageSize}) =>
          throw StateError('Unexpected chat history request'),
      sendMessage: (_, {required text, attachments}) =>
          throw StateError('Unexpected chat send'),
      getAttachment: (_, _) =>
          throw StateError('Unexpected chat attachment request'),
      getUnreadCount: (_) async => const Ok(0),
      markAllRead: (_) => throw StateError('Unexpected chat mark read'),
    ),
  );

  GoRouter buildRouter({
    required Exchange exchange,
    required String initialLocation,
  }) {
    final routes = ExchangeSettingsRouter.routes(
      ExchangeSettingsHost(
        networkOf: (_) => NetworkEnv.mainnet,
        isSuperuser: (_) => false,
        title: (_) => 'Exchange settings',
        signedOutMessage: (_) => 'Sign in',
        onOpenTransactions: (_) {},
      ),
      exchange: () => exchange,
      preferences: () => throw StateError('Unexpected preferences'),
      homePath: '/wallet',
      onExit: (_) {},
      payoutFields: (
        validate: (_, _) async => null,
        buildField: ({
          required type,
          required value,
          required hint,
          required enabled,
          required onChanged,
          required onValidationChanged,
        }) => const SizedBox.shrink(),
      ),
    );
    return GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/settings',
          builder: (_, _) => const SizedBox.shrink(),
          routes: routes,
        ),
      ],
    );
  }

  RecipientsServices servicesFor(
    List<Recipient> stored,
    void Function() onAdd,
  ) {
    final getPreferred = _MockGetPreferredJurisdiction();
    final getSepa = _MockGetSepaAvailability();
    final getOwner = _MockGetAccountOwnerName();
    final addRecipient = _MockAddRecipient();
    final getRecipients = _MockGetRecipients();
    final checkSinpe = _MockCheckSinpe();
    final listBillers = _MockListCadBillers();

    when(getPreferred.execute)
        .thenAnswer((_) async => const Ok(Jurisdiction.canada));
    when(getSepa.execute).thenAnswer(
      (_) async => const Ok(ConfidentialSepaAvailability.unavailable),
    );
    when(getOwner.execute).thenAnswer(
      (_) async => const Ok(
        AccountOwnerName(firstName: 'Satoshi', lastName: 'Nakamoto'),
      ),
    );
    when(() => getRecipients.execute(any())).thenAnswer(
      (_) async => Ok(
        GetRecipientsResult(
          recipients: List<Recipient>.unmodifiable(stored),
          totalRecipients: stored.length,
        ),
      ),
    );
    when(() => addRecipient.execute(any())).thenAnswer((invocation) async {
      onAdd();
      final params =
          invocation.positionalArguments.single as AddRecipientParams;
      final created = Recipient.create(
        recipientId: 'rec-${stored.length + 1}',
        userId: 'user-1',
        userNbr: 1,
        isArchived: false,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        details: params.recipientDetails.toDomain(),
      );
      stored.add(created);
      return Ok(AddRecipientResult(recipient: created));
    });

    return (
      createRecipientsBloc: (filter, onSelected) => RecipientsBloc(
        allowedRecipientFilters: filter,
        onRecipientSelectedHook: onSelected,
        getPreferredJurisdictionUsecase: getPreferred,
        getConfidentialSepaAvailabilityUsecase: getSepa,
        getAccountOwnerNameUsecase: getOwner,
        addRecipientUsecase: addRecipient,
        getRecipientsUsecase: getRecipients,
        checkSinpeUsecase: checkSinpe,
        listCadBillersUsecase: listBillers,
      ),
      createVirtualIbanCubit: () => throw StateError('Unexpected virtual IBAN'),
      createActivationCubit: (_) => throw StateError('Unexpected activation'),
    );
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    required Exchange exchange,
    required GoRouter router,
    required RecipientsServices services,
  }) async {
    await tester.pumpWidget(
      ExchangeSessionScope(
        exchange: () => exchange,
        preferences: () => throw StateError('Unexpected preferences'),
        child: RecipientsScope.withServices(
          services: services,
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('en'),
            theme: ThemeData(extensions: testBullExtensions),
            localizationsDelegates:
                ExchangeLocalizations.localizationsDelegates,
            supportedLocales: ExchangeLocalizations.supportedLocales,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Exchange Settings Recipients entry opens standalone recipients management route',
    (tester) async {
      final stored = [
        recipientFixture(
          'rec-1',
          RecipientType.interacEmailCad,
          isOwner: true,
          name: 'Alice Own',
        ).recipient,
        recipientFixture(
          'rec-2',
          RecipientType.sepaEur,
          isOwner: false,
          firstname: 'Bob',
          lastname: 'ThirdParty',
        ).recipient,
      ];
      final exchange = buildExchange();
      final router = buildRouter(
        exchange: exchange,
        initialLocation: '/settings/exchange-settings',
      );
      addTearDown(router.dispose);

      await pumpApp(
        tester,
        exchange: exchange,
        router: router,
        services: servicesFor(stored, () {}),
      );

      expect(find.byType(ExchangeSettingsScreen), findsOneWidget);
      await tester.tap(find.text('Recipients'));
      await tester.pumpAndSettle();

      expect(find.byType(RecipientsManagementScreen), findsOneWidget);
      expect(
        GoRouterState.of(
          tester.element(find.byType(RecipientsManagementScreen)),
        ).uri.path,
        '/settings/exchange-recipients',
      );
      expect(
        find.descendant(
          of: find.byType(BullTopBar),
          matching: find.text('Recipients'),
        ),
        findsOneWidget,
      );
      expect(find.text('Select Recipient'), findsNothing);
      expect(find.text('Who are you paying?'), findsNothing);
      expect(find.byType(BullButton), findsNothing);
      expect(find.text('Alice Own'), findsOneWidget);
      expect(find.text('Bob ThirdParty'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ExchangeSettingsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'adding a recipient in management mode returns to the refreshed list on the same route',
    (tester) async {
      final stored = [
        recipientFixture(
          'rec-1',
          RecipientType.interacEmailCad,
          isOwner: true,
          name: 'Alice Existing',
        ).recipient,
      ];
      var addCalls = 0;
      final exchange = buildExchange();
      final router = buildRouter(
        exchange: exchange,
        initialLocation: '/settings/exchange-recipients',
      );
      addTearDown(router.dispose);

      await pumpApp(
        tester,
        exchange: exchange,
        router: router,
        services: servicesFor(stored, () => addCalls++),
      );

      expect(find.byType(RecipientsListTab), findsOneWidget);
      expect(find.text('Alice Existing'), findsOneWidget);

      await tester.tap(find.text('New Recipient'));
      await tester.pumpAndSettle();
      expect(find.byType(NewRecipientTab), findsOneWidget);

      await tester.tap(find.text('Email Money Transfer'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'bob@example.com');
      await tester.enterText(fields.at(1), 'Bob New');
      await tester.enterText(fields.at(2), 'Favorite color');
      await tester.enterText(fields.at(3), 'orange123');
      await tester.pump();

      final submit = find.byType(BullButton);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(addCalls, 1);
      expect(find.byType(RecipientsManagementScreen), findsOneWidget);
      expect(find.byType(RecipientsListTab), findsOneWidget);
      expect(find.byType(NewRecipientTab), findsNothing);
      expect(
        GoRouterState.of(
          tester.element(find.byType(RecipientsManagementScreen)),
        ).uri.path,
        '/settings/exchange-recipients',
      );
      expect(find.text('Alice Existing'), findsOneWidget);
      expect(find.text('Bob New'), findsOneWidget);
    },
  );
}
