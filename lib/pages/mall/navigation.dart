enum MallDestination {
  home('商城', 'https://mall.bilibili.com/'),
  category('分类', 'https://mall.bilibili.com/category.html?noTitleBar=1'),
  cart(
    '购物车',
    'https://mall.bilibili.com/neul/index.html?page=mall_cart&noTitleBar=1',
  ),
  account(
    '商城账户',
    'https://mall.bilibili.com/neul/index.html?page=box_me&noTitleBar=1',
  );

  const MallDestination(this.label, this.url);
  final String label;
  final String url;

  static MallDestination? fromUri(Uri uri) {
    if (uri.host != 'mall.bilibili.com') return null;
    return switch (uri.path) {
      '/' || '/index.html' => home,
      '/category.html' => category,
      '/cart.html' => cart,
      '/neul/index.html' => switch (uri.queryParameters['page']
          ?.toLowerCase()) {
        'mall_cart' => cart,
        'box_me' => account,
        _ => null,
      },
      _ => null,
    };
  }
}

enum MallTicketDestination {
  activity(
    '漫展演出',
    'https://show.bilibili.com/platform/home.html',
  ),
  movie(
    '电影',
    'https://mall.bilibili.com/neul-next/ticket/movieHome.html?noTitleBar=1',
  ),
  collection(
    '票务收藏',
    'https://mall.bilibili.com/neul-next/ticket/collection.html?noTitleBar=1',
  ),
  electronicTicket(
    '电子票',
    // Ticket detail needs an order ID. Start at the official order picker.
    'https://mall.bilibili.com/orderlist.html?noTitleBar=1',
  );

  const MallTicketDestination(this.label, this.url);
  final String label;
  final String url;
}

enum MallPageKind {
  product('商品详情'),
  search('搜索'),
  catalog('分类'),
  cart('购物车'),
  ticketActivity('漫展演出'),
  ticketDetail('活动详情'),
  ticketMovie('电影'),
  ticketCollection('票务收藏'),
  ticketOrder('订单中心'),
  receiving('待收货'),
  webTicket('电子票'),
  orderDetail('订单详情'),
  account('商城账户'),
  address('地址管理'),
  coupon('优惠券'),
  service('在线客服'),
  aftersale('退换/售后');

  const MallPageKind(this.label);
  final String label;
}

abstract final class MallNavigation {
  static const adapterHosts = {'mall.bilibili.com', 'show.bilibili.com'};

  static bool isAdapterOrigin(Uri uri) =>
      isOfficial(uri) && adapterHosts.contains(uri.host);

  static const maxSecondaryDepth = 2;
  static final ticketOrders = Uri.parse(
    MallTicketDestination.electronicTicket.url,
  );

  static bool supportsTicketHighlight(MallPageKind? kind) => const {
    MallPageKind.webTicket,
    MallPageKind.ticketOrder,
    MallPageKind.orderDetail,
  }.contains(kind);

  static bool refreshAfterSessionChange(Uri uri) =>
      MallDestination.fromUri(uri) != null ||
      const {
        MallPageKind.ticketOrder,
        MallPageKind.receiving,
        MallPageKind.ticketCollection,
        MallPageKind.webTicket,
      }.contains(pageKind(uri));

  static const mallTicketDetails = {
    '/neul-next/ticket-renovation/detail.html',
    '/neul-next/ticket/detail.html',
    '/mall-dayu/neul-next/ticket/detail.html',
  };

  static MallPageKind? pageKind(Uri uri) {
    if (!isOfficial(uri)) return null;
    if (uri.host == 'service.bilibili.com') return MallPageKind.service;
    final path = uri.path.toLowerCase();
    if ((uri.host == 'show.bilibili.com' &&
            path == '/m/platform/eticket.html') ||
        (uri.host == 'mall.bilibili.com' &&
            const {
              '/neul-next/ticket/eticket.html',
              '/mall-dayu/neul-next/ticket/eticket.html',
            }.contains(path))) {
      return MallPageKind.webTicket;
    }
    if (isTicketActivity(uri)) return MallPageKind.ticketActivity;
    if (isTicketDetail(uri)) return MallPageKind.ticketDetail;
    if (uri.host == 'mall.bilibili.com') {
      if (uri.path == '/neul-next/ticket/movieHome.html') {
        return MallPageKind.ticketMovie;
      }
      if (uri.path == '/neul-next/ticket/collection.html') {
        return MallPageKind.ticketCollection;
      }
      if (uri.path == '/orderlist.html') return _orderListKind(uri);
      if (uri.path == '/orderdetail.html') return MallPageKind.orderDetail;
      if (uri.path == '/addresslist.html') return MallPageKind.address;
      if (uri.path == '/couponlist.html') return MallPageKind.coupon;
    }
    if (uri.host != 'mall.bilibili.com') return null;
    if (isProductDetail(uri)) return MallPageKind.product;
    if (const {
      '/category.html',
      '/list.html',
      '/newlist.html',
    }.contains(uri.path)) {
      return MallPageKind.catalog;
    }
    if (uri.path == '/neul/index.html' || uri.path == '/neul-next/index.html') {
      return switch (uri.queryParameters['page']?.toLowerCase()) {
        'mall_cart' => MallPageKind.cart,
        'box_me' => MallPageKind.account,
        'flow_searchresult' => MallPageKind.search,
        'aftersale_list' ||
        'aftersale_listrefund' ||
        'aftersale_aftersalelist' ||
        'aftersale_detail' ||
        'aftersale_detailrefund' => MallPageKind.aftersale,
        'order_list' ||
        'mall_orderlist' ||
        'ticket_orderlist' => _orderListKind(uri),
        'order_detail' ||
        'mall_orderdetail' ||
        'ticket_orderdetail' => MallPageKind.orderDetail,
        'address_list' || 'mall_addresslist' => MallPageKind.address,
        'ticket_eticket' => MallPageKind.webTicket,
        _ => null,
      };
    }
    return null;
  }

  static MallPageKind _orderListKind(Uri uri) =>
      (uri.queryParameters['hashstatus'] ?? uri.queryParameters['status']) ==
          '3'
      ? MallPageKind.receiving
      : MallPageKind.ticketOrder;

  static bool isGenericLanding(Uri uri) =>
      isOfficial(uri) &&
      uri.host == 'mall.bilibili.com' &&
      uri.path == '/neul-next/index.html' &&
      (uri.queryParameters['page']?.isEmpty ?? true);

  static String? webFamily(MallPageKind? kind) => switch (kind) {
    .ticketOrder => 'ticket-order',
    .receiving => 'receiving',
    .orderDetail => 'order-detail',
    .aftersale => 'aftersale',
    .address => 'address',
    .webTicket => 'ticket-web',
    .coupon => 'coupon',
    _ => null,
  };

  static Uri? shareLink(Uri uri) => switch (pageKind(uri)) {
    .product =>
      uri
          .replace(
            queryParameters: {
              'page': ?uri.queryParameters['page'],
              'itemsId': uri.queryParameters['itemsId']!,
            },
          )
          .removeFragment(),
    .ticketDetail =>
      uri
          .replace(
            queryParameters: {'id': uri.queryParameters['id']!},
          )
          .removeFragment(),
    _ => null,
  };

  static bool isTicketActivity(Uri uri) =>
      isOfficial(uri) &&
      ((uri.host == 'show.bilibili.com' &&
              const {
                '/platform/home.html',
                '/platform/search.html',
                '/m/platform/home.html',
                '/m/platform/search.html',
              }.contains(uri.path)) ||
          (uri.host == 'mall.bilibili.com' &&
              uri.path == '/neul-next/ticket/home.html'));

  static bool isTicketDetail(Uri uri) =>
      isOfficial(uri) &&
      uri.queryParameters['id']?.isNotEmpty == true &&
      ((uri.host == 'show.bilibili.com' &&
              const {
                '/platform/detail.html',
                '/m/platform/detail.html',
                '/h5/detail.html',
              }.contains(uri.path)) ||
          (uri.host == 'mall.bilibili.com' &&
              mallTicketDetails.contains(uri.path)));

  static bool opensSecondary(Uri current, Uri target) {
    final from = pageKind(current);
    final to = pageKind(target);
    const orderLists = {MallPageKind.ticketOrder, MallPageKind.receiving};
    return to != null &&
        to != MallPageKind.account &&
        to != from &&
        !(orderLists.contains(from) &&
            (orderLists.contains(to) || to == MallPageKind.orderDetail));
  }

  static bool isProductDetail(Uri uri) =>
      isOfficial(uri) &&
      uri.host == 'mall.bilibili.com' &&
      uri.queryParameters['itemsId']?.isNotEmpty == true &&
      (uri.path == '/detail.html' ||
          (uri.path == '/neul-next/detailuniversal/detail.html' &&
              uri.queryParameters['page']?.toLowerCase() ==
                  'detailuniversal_detail'));

  static bool isOfficial(Uri uri) =>
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      (const {
            'mall.bilibili.com',
            'show.bilibili.com',
            'passport.bilibili.com',
          }.contains(uri.host) ||
          (uri.host == 'service.bilibili.com' &&
              uri.path == '/v2/chat/h5/index.html'));

  static Uri normalize(Uri uri) {
    // The official homepage links this public list alias. The same page was
    // verified on mall.bilibili.com; keep its parameters and B-site session.
    if (uri.scheme == 'https' &&
        uri.port == 443 &&
        uri.host == 'www.biligo.com' &&
        uri.path == '/list.html') {
      return uri.replace(host: 'mall.bilibili.com');
    }
    if (uri.scheme == 'bilibili' && uri.host == 'mall' && uri.path == '/web') {
      final target = Uri.tryParse(uri.queryParameters['url'] ?? '');
      if (target != null && isOfficial(target)) return normalize(target);
    }
    if (uri.scheme == 'http' &&
        const {
          'mall.bilibili.com',
          'show.bilibili.com',
          'passport.bilibili.com',
        }.contains(uri.host)) {
      uri = uri.replace(scheme: 'https');
    }
    if (uri.host == 'mall.bilibili.com' && uri.path == '/cart.html') {
      return uri.replace(
        scheme: 'https',
        path: '/neul/index.html',
        queryParameters: {
          ...uri.queryParametersAll,
          'page': ['mall_cart'],
        },
      );
    }
    return uri;
  }

  static Uri accountNavigation(Uri target) {
    if (pageKind(target) == MallPageKind.webTicket &&
        target.queryParameters.keys.every(
          (key) => key == 'page' || key == 'noTitleBar',
        ) &&
        (!target.hasFragment || target.fragment == 'noReffer=true')) {
      return ticketOrders;
    }
    return target;
  }
}
